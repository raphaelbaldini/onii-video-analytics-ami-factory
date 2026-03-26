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
}

build {
  name    = "video-worker-ami"
  sources = ["source.amazon-ebs.worker"]

  provisioner "shell" {
    script = "../scripts/bootstrap_worker.sh"
  }

  provisioner "shell" {
    script = "../scripts/validate_ami.sh"
  }

  post-processor "manifest" {
    output = "packer-manifest.json"
  }
}
