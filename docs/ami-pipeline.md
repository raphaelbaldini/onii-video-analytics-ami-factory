# AMI Factory Pipeline

This document describes a recommended AMI build and promotion flow for the video worker ASG.

## Goal

Produce immutable, versioned GPU worker AMIs and promote them safely to environments consumed by Pulumi.

## Pipeline Components

- Source: worker-image repository (`packer/`, bootstrap scripts, validation tests)
- CodePipeline: release orchestration
- CodeBuild: run packer build and tests
- AWS account image sharing (optional): for multi-account promotion
- SSM Parameter Store: environment AMI pointer

## Suggested Stages

1. **Source**
   - Trigger on main branch or tagged release.
2. **BuildImage**
   - Run Packer to create AMI with:
     - NVIDIA drivers / CUDA runtime
     - Docker + NVIDIA runtime
     - video worker runtime prerequisites
3. **SmokeTest**
   - Launch temporary EC2 from new AMI.
   - Validate:
     - GPU available
     - worker service starts
     - model artifact can be pulled
4. **Publish**
   - Write AMI ID to SSM parameter:
     - `/onii-video/dev/worker/ami-id`
   - Optional approval before updating `/stage/` and `/prod/`.

## Pulumi Integration

Pulumi stack reads:

- `onii-video-analytics:workerAmiSsmParameter`

Example:

```bash
pulumi config set onii-video-analytics:workerAmiSsmParameter /onii-video/dev/worker/ami-id
```

When SSM parameter changes, run `pulumi up` to refresh launch template with new AMI.

## App Code Delivery Choices

Two valid patterns:

- **Fully baked**: include app code in AMI
  - Fastest startup, strongest immutability
  - Requires AMI rebuild for every app release
- **Hybrid (recommended)**: bake runtime in AMI, pull app artifact at boot
  - Faster app iteration
  - Still keeps stable base image

## Recommended for This Project

- Bake GPU stack + dependencies into AMI
- Pull versioned worker artifact from S3/ECR at startup
- Pass app version through SSM or launch template user data
- Keep rollback simple by switching version pointer and/or AMI parameter
