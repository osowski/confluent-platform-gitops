terraform {
  required_version = ">= 1.11, < 2.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    # Run the bootstrap steps in terraform/REMOTE_STATE.md to create the bucket
    # before running terraform init for the first time.
    bucket       = "confluent-platform-gitops-tfstate"
    key          = "eks-demo-egress/terraform.tfstate"
    region       = "us-east-1"
    encrypt      = true
    use_lockfile = true
  }
}

locals {
  mandatory_tags = merge(var.common_tags, {
    cflt_keep_until = var.cflt_keep_until
  })
}

provider "aws" {
  region = var.aws_region
  default_tags {
    tags = local.mandatory_tags
  }
  # Ignore tags added by Confluent's Divvy compliance scanner — managed externally
  ignore_tags {
    key_prefixes = ["divvy"]
  }
}

# Egress IP for the cluster's single NAT gateway. It lives outside the cluster root so
# that destroying and rebuilding the cluster keeps the same public IP, which external
# IP allowlists pin. The cluster root finds it by its Name tag.
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "${var.cluster_name}-nat-egress"
  }

  lifecycle {
    prevent_destroy = true
  }
}
