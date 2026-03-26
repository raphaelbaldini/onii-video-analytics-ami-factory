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

## Notes

- This starter installs runtime dependencies only. Add CUDA/NVIDIA-specific steps as needed for your worker stack.
- Prefer immutable rollout via ASG updates and avoid in-place configuration drift.
