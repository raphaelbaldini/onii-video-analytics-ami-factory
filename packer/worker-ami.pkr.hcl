packer {
  required_plugins {
    amazon = {
      version = ">= 1.2.0"
      source  = "github.com/hashicorp/amazon"
    }
  }
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

variable "project_prefix" {
  type    = string
  default = "onii-video"
}

variable "instance_type" {
  type    = string
  default = "g4dn.xlarge"
}

variable "base_ami_id" {
  type    = string
  default = ""
}

variable "worker_repo" {
  type        = string
  description = "Git clone URL for the worker application baked into the AMI"
  default     = "https://github.com/raphaelbaldini/onii-video-analytics-worker.git"
}

variable "worker_version" {
  type        = string
  description = "Branch name or full/short commit SHA to checkout when baking the AMI"
  default     = "main"
}

variable "worker_env_ssm_parameter" {
  type        = string
  description = "Optional: SSM parameter name whose value is the full worker dotenv file (KEY=value lines). If set, takes precedence over worker_env_ssm_path."
  default     = ""
}

variable "worker_env_ssm_path" {
  type        = string
  description = "SSM path prefix for get-parameters-by-path; last path segment of each parameter name becomes the env var name."
  default     = ""
}

locals {
  ami_name = "${var.project_prefix}-worker-${formatdate("YYYYMMDD-hhmmss", timestamp())}"
}

data "amazon-ami" "base" {
  region = var.aws_region
  filters = {
    name                = "amzn2-ami-hvm-*-x86_64-gp2"
    virtualization-type = "hvm"
    root-device-type    = "ebs"
  }
  owners      = ["amazon"]
  most_recent = true
}

source "amazon-ebs" "worker" {
  region        = var.aws_region
  instance_type = var.instance_type
  ssh_username  = "ec2-user"
  ami_name      = local.ami_name
  ami_description = "GPU-capable worker AMI for onii video analytics"
  associate_public_ip_address = true

  source_ami = var.base_ami_id != "" ? var.base_ami_id : data.amazon-ami.base.id

  tags = {
    Name        = local.ami_name
    Project     = var.project_prefix
    Environment = "dev"
    Role        = "video-worker"
    ManagedBy   = "packer"
  }

  # Allow bootstrap to read worker env from SSM during the bake (SecureString needs KMS decrypt).
  temporary_iam_instance_profile_policy_document {
    Version = "2012-10-17"
    Statement {
      Effect = "Allow"
      Action = [
        "ssm:GetParameter",
        "ssm:GetParameters",
        "ssm:GetParametersByPath",
      ]
      Resource = ["*"]
    }
    Statement {
      Effect = "Allow"
      Action = [
        "kms:Decrypt",
      ]
      Resource = ["*"]
    }
  }
}

build {
  name    = "video-worker-ami"
  sources = ["source.amazon-ebs.worker"]

  provisioner "shell" {
    environment_vars = [
      "AWS_DEFAULT_REGION=${var.aws_region}",
      "WORKER_REPO=${var.worker_repo}",
      "WORKER_VERSION=${var.worker_version}",
      "WORKER_ENV_SSM_PARAMETER=${var.worker_env_ssm_parameter}",
      "WORKER_ENV_SSM_PATH=${var.worker_env_ssm_path}",
    ]
    script = "../scripts/bootstrap_worker.sh"
  }

  provisioner "shell" {
    script = "../scripts/validate_ami.sh"
  }

  post-processor "manifest" {
    output = "packer-manifest.json"
  }
}
