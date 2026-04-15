# Worker environment in SSM Parameter Store

During the AMI bake, [`scripts/bootstrap_worker.sh`](../scripts/bootstrap_worker.sh) reads worker configuration from **AWS Systems Manager Parameter Store** and writes `/etc/video-worker/env` for systemd. Nothing account-specific is hardcoded in the script.

## Choose one mode

### A. Single parameter (dotenv body)

Set **`WORKER_ENV_SSM_PARAMETER`** (Packer / CodeBuild env) to the **full parameter name**, for example `/onii-video/dev/worker/environment`.

The parameter **value** must be plain text in dotenv form:

```text
AWS_REGION=us-east-1
INGEST_QUEUE_URL=https://sqs.us-east-1.amazonaws.com/123456789012/my-ingest-queue
STAGE2_QUEUE_URL=https://sqs.us-east-1.amazonaws.com/123456789012/my-stage2-queue
RESULTS_TABLE_NAME=my-detection-results
CONFIDENCE_THRESHOLD=0.60
MODEL_STAGE1=yolov8n.pt
MODEL_STAGE2=yolov8m.pt
WORK_DIR=/tmp/onii-worker
```

Create with AWS CLI (String type):

```bash
aws ssm put-parameter \
  --name /onii-video/dev/worker/environment \
  --type String \
  --value "$(cat worker.env)" \
  --overwrite
```

Use **SecureString** if you prefer encryption at rest (the Packer build instance is allowed `kms:Decrypt` for the bake).

### B. Multiple parameters under a path (default for CodeBuild)

If **`WORKER_ENV_SSM_PARAMETER`** is empty, the bake uses **`WORKER_ENV_SSM_PATH`**. When that is also empty, CodeBuild sets:

`/${PROJECT_PREFIX}/dev/worker/env`

(for default `PROJECT_PREFIX=onii-video` → `/onii-video/dev/worker/env`)

Create one SSM parameter per variable; the **last segment of the name** becomes the env var name:

| Parameter name | Becomes in `/etc/video-worker/env` |
|----------------|-------------------------------------|
| `/onii-video/dev/worker/env/AWS_REGION` | `AWS_REGION=...` |
| `/onii-video/dev/worker/env/INGEST_QUEUE_URL` | `INGEST_QUEUE_URL=...` |

Example:

```bash
PREFIX=/onii-video/dev/worker/env
aws ssm put-parameter --name "${PREFIX}/AWS_REGION" --type String --value us-east-1 --overwrite
aws ssm put-parameter --name "${PREFIX}/INGEST_QUEUE_URL" --type String --value "https://sqs..." --overwrite
# ...repeat for each key
```

## IAM

- **Packer build instance**: the template adds a **temporary** instance profile policy so the bake can call `ssm:GetParameter*`, `ssm:GetParametersByPath`, and `kms:Decrypt` (for SecureString). If you set a fixed `iam_instance_profile` on the Packer builder instead, add the same SSM/KMS permissions to that role yourself.
- **Runtime EC2 workers** do not need SSM access for this file: values are **snapshotted into the AMI** at bake time. To pick up new queue URLs without rebaking, you would need a separate pattern (e.g. user-data or a boot script that reads SSM).

## Overrides in CodeBuild

Set repository or project environment variables:

- `WORKER_ENV_SSM_PARAMETER` — use single-parameter mode.
- `WORKER_ENV_SSM_PATH` — use path mode (and leave `WORKER_ENV_SSM_PARAMETER` empty).

If both are empty, the build defaults the path to `/${PROJECT_PREFIX}/dev/worker/env` as described above.
