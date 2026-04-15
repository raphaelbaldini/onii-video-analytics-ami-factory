# GitHub Actions → CodeBuild (OIDC)

Use this so pushes to **onii-video-analytics-worker** can start the AMI CodeBuild project without long-lived AWS access keys.

## AWS CodeConnections vs GitHub Actions OIDC (two different things)

- **AWS CodeConnections** (formerly *AWS CodeStar Connections*, [renamed March 2024](https://aws.amazon.com/about-aws/whats-new/2024/03/aws-codeconnections-formerly-codestar-connections/)) is how **CodeBuild authenticates to GitHub** to clone the **AMI factory** repository. You create a connection in the console, authorize it (one-time interactive step), and use an ARN like `arn:aws:codeconnections:region:account:connection/...`. Newer guidance often uses **GitHub App** connections; see [GitHub App connections in CodeBuild](https://docs.aws.amazon.com/codebuild/latest/userguide/connections-github-app.html).

- **GitHub Actions OIDC** is how **GitHub** assumes an **IAM role** in your account to call `codebuild:StartBuild`. It does **not** replace CodeConnections for the clone step.

The [CodeBuild User Guide RSS](https://docs.aws.amazon.com/codebuild/latest/userguide/aws-codebuild-user-guide-updates.rss) announces image/runtime updates (for example Amazon Linux 2023 / Ubuntu image lines). Pin or change the CodeBuild environment image in Pulumi (`pulumi_aws_modules.ci.create_codebuild_worker_ami_project`, `image=` argument) when you want to match those releases.

## 1. IAM identity provider (one per account)

If you do not already have GitHub OIDC:

- Provider URL: `https://token.actions.githubusercontent.com`
- Audience: `sts.amazonaws.com`

(AWS console: **IAM → Identity providers → Add**, or use CloudFormation/Terraform.)

## 2. IAM role for GitHub Actions

Create a role (example name: `github-onii-worker-ami-trigger`) with:

**Trust policy** (replace `OWNER`, `REPO`, and optionally restrict to `ref:refs/heads/main`):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::ACCOUNT_ID:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": "repo:OWNER/REPO:*"
        }
      }
    }
  ]
}
```

Tighter trust (only `main` and workflow file):

```json
"token.actions.githubusercontent.com:sub": [
  "repo:OWNER/REPO:ref:refs/heads/main",
  "repo:OWNER/REPO:workflow:Trigger worker AMI build:*"
]
```

**Permission policy** (replace project name or use ARN):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["codebuild:StartBuild"],
      "Resource": "arn:aws:codebuild:REGION:ACCOUNT_ID:project/YOUR_CODEBUILD_PROJECT_NAME"
    }
  ]
}
```

## 3. Optional: provision with Pulumi (`onii-video-analytics-infra`)

If you use stack config `enableAmiCiResources: true` (plus `githubOrg`, `codeConnectionsArn`, etc.), the infra stack creates the OIDC provider (optional), CodeBuild project, and trigger IAM role. After `pulumi up`, copy outputs into GitHub:

| Output | GitHub |
|--------|--------|
| `githubActionsAmiTriggerRoleArn` | Secret `AWS_ROLE_TO_ASSUME` |
| `workerAmiCodeBuildProjectName` | Variable `CODEBUILD_AMI_PROJECT` |

See `ci_resources.py` in the infra repo for prerequisites (CodeStar connection, same-account OIDC provider).

## 4. GitHub repository configuration (worker repo)

| Kind    | Name                     | Value |
|---------|--------------------------|-------|
| Secret  | `AWS_ROLE_TO_ASSUME`     | IAM role ARN from step 2 |
| Variable| `CODEBUILD_AMI_PROJECT`  | CodeBuild project name (same as in AWS console) |
| Variable| `AWS_REGION` (optional)  | e.g. `us-east-1` (workflow defaults to `us-east-1`) |
| Variable| `WORKER_REPO_GIT_URL` (optional) | Full `https://...git` if not github.com |

## 5. CodeBuild project

- Source: **ami-factory** repository (this repo), branch that contains `buildspec.yml`.
- Environment must allow the buildspec defaults or overrides for `WORKER_VERSION` and `WORKER_REPO` (set automatically by the worker workflow via `start-build --environment-variables-override`).

When the worker workflow runs, it passes `WORKER_VERSION=${GITHUB_SHA}` so the baked AMI matches that commit.
