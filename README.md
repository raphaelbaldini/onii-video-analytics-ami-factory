# AMI Factory Starter

Starter scaffold for building and publishing GPU worker AMIs for the `onii-video-analytics` ASG.

This folder can live here temporarily, but recommended long-term home is a separate repository (for independent release cadence).

## What This Includes

- `packer/worker-ami.pkr.hcl`: Packer template to build AMI
- `buildspec.yml`: CodeBuild pipeline script for validate/build/publish
- `scripts/bootstrap_worker.sh`: package/runtime bootstrap
- `scripts/validate_ami.sh`: smoke checks executed during AMI build

## Build Flow

1. CodePipeline triggers CodeBuild.
2. CodeBuild runs:
   - `packer init`
   - `packer validate`
   - `packer build`
3. AMI ID is extracted from manifest.
4. AMI ID is written to SSM Parameter Store:
   - default: `/onii-video/dev/worker/ami-id`
5. Pulumi stack reads that SSM parameter and updates launch template on `pulumi up`.

## Required CodeBuild Environment Variables

- `AWS_REGION` (example: `us-east-1`)
- `PROJECT_PREFIX` (example: `onii-video`)
- `AMI_SSM_PARAMETER` (example: `/onii-video/dev/worker/ami-id`)
- `BASE_AMI_ID` (optional; explicit base AMI)
- `INSTANCE_TYPE` (optional; default `g4dn.xlarge`)
- `WORKER_VERSION` (optional; branch or commit SHA baked into the AMI — default `main`; GitHub Actions sets this to the worker commit SHA)
- `WORKER_REPO` (optional; git URL for the worker app — default public GitHub URL in `buildspec.yml`)
- `WORKER_ENV_SSM_PARAMETER` / `WORKER_ENV_SSM_PATH` (optional; how bootstrap loads worker env from SSM — see [docs/worker-ssm-environment.md](docs/worker-ssm-environment.md))

## Trigger AMI build from the worker repo (isolated repos)

The worker repository includes a workflow that calls `codebuild:StartBuild` with `WORKER_VERSION` pinned to the pushed commit. Set up IAM OIDC and GitHub secrets/variables as described in [docs/github-oidc-codebuild.md](docs/github-oidc-codebuild.md).

## Notes

- This starter installs runtime dependencies only. Add CUDA/NVIDIA-specific steps as needed for your worker stack.
- Prefer immutable rollout via ASG updates and avoid in-place configuration drift.
