# Plans the module against a mocked AWS provider to check that each version input
# either keeps the "latest" lookup (unset) or is used as given (set). The node group
# and add-on runs check what this module passes to the EKS module: that module
# resolves add-on versions and AMI releases only once the cluster exists.
# Run from this directory: terraform init -backend=false && terraform test

mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_data "aws_caller_identity" {
    defaults = { arn = "arn:aws:iam::000000000000:user/test", account_id = "000000000000" }
  }
  mock_data "aws_iam_session_context" {
    defaults = { issuer_arn = "arn:aws:iam::000000000000:user/test" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws", dns_suffix = "amazonaws.com" }
  }
  mock_data "aws_ami" {
    defaults = { id = "ami-latest" }
  }
  override_data {
    target = data.aws_availability_zones.available
    values = { names = ["us-east-1a", "us-east-1b", "us-east-1c"] }
  }
  override_data {
    target = data.aws_vpc_endpoint_service.ssm
    values = { availability_zones = ["us-east-1a", "us-east-1b", "us-east-1c"] }
  }
}

variables {
  aws_region             = "us-east-1"
  cluster_name           = "test"
  kubernetes_version     = "1.35"
  platform_zone_id       = "Z000TEST"
  platform_domain        = "platform.example.com"
  vpc_cidr               = "10.0.0.0/16"
  node_instance_type     = "t3.large"
  node_desired_size      = 1
  node_min_size          = 1
  node_max_size          = 1
  gpu_node_group_enabled = true
  common_tags            = {}
  infra_binaries_bucket  = "test-bucket"
  proxy_version          = "0.0.0"
}

run "bastion_ami_latest_by_default" {
  command = plan

  assert {
    condition     = length(data.aws_ami.amazon_linux_2023) == 1
    error_message = "Without bastion_ami_id, the module must look up the latest Amazon Linux 2023 AMI."
  }
  assert {
    condition     = aws_instance.bastion.ami == "ami-latest"
    error_message = "Without bastion_ami_id, the bastion must use the looked-up AMI."
  }
}

run "bastion_ami_pinned" {
  command = plan

  variables {
    bastion_ami_id = "ami-0123456789abcdef0"
  }

  assert {
    condition     = length(data.aws_ami.amazon_linux_2023) == 0
    error_message = "With bastion_ami_id set, the module must not look up an AMI."
  }
  assert {
    condition     = aws_instance.bastion.ami == "ami-0123456789abcdef0"
    error_message = "With bastion_ami_id set, the bastion must use it."
  }
}

run "node_ami_release_latest_by_default" {
  command = plan

  assert {
    condition = alltrue([
      for name in ["workers-v2", "gpu"] :
      local.eks_managed_node_groups[name].use_latest_ami_release_version && local.eks_managed_node_groups[name].ami_release_version == null
    ])
    error_message = "Without node_ami_release_version, both node groups must use the latest AMI release."
  }
}

run "node_ami_release_pinned" {
  command = plan

  variables {
    node_ami_release_version = "1.35.9-20261031"
  }

  assert {
    condition = alltrue([
      for name in ["workers-v2", "gpu"] :
      !local.eks_managed_node_groups[name].use_latest_ami_release_version && local.eks_managed_node_groups[name].ami_release_version == "1.35.9-20261031"
    ])
    error_message = "With node_ami_release_version set, both node groups must use it and not the latest release."
  }
}

run "gpu_node_ami_release_override" {
  command = plan

  variables {
    node_ami_release_version     = "1.35.9-20261031"
    gpu_node_ami_release_version = "1.35.9-20261101"
  }

  assert {
    condition     = local.eks_managed_node_groups["gpu"].ami_release_version == "1.35.9-20261101" && !local.eks_managed_node_groups["gpu"].use_latest_ami_release_version
    error_message = "gpu_node_ami_release_version must override the GPU group's release."
  }
  assert {
    condition     = local.eks_managed_node_groups["workers-v2"].ami_release_version == "1.35.9-20261031"
    error_message = "gpu_node_ami_release_version must not change workers-v2."
  }
}

run "addon_versions_latest_by_default" {
  command = plan

  assert {
    condition = alltrue([
      for name in ["vpc-cni", "kube-proxy", "coredns"] :
      local.eks_addons[name].most_recent && local.eks_addons[name].addon_version == null
    ])
    error_message = "Without addon_versions, every add-on must use the latest version for the Kubernetes version."
  }
}

run "addon_version_pinned" {
  command = plan

  variables {
    addon_versions = { coredns = "v1.13.1-eksbuild.1" }
  }

  assert {
    condition     = local.eks_addons["coredns"].addon_version == "v1.13.1-eksbuild.1" && !local.eks_addons["coredns"].most_recent
    error_message = "A pinned add-on must use its version and not look up the latest."
  }
  assert {
    condition = alltrue([
      for name in ["vpc-cni", "kube-proxy"] :
      local.eks_addons[name].most_recent && local.eks_addons[name].addon_version == null
    ])
    error_message = "Pinning one add-on must leave the others on the latest version."
  }
}

run "addon_versions_rejects_unknown_addon" {
  command = plan

  variables {
    addon_versions = { core-dns = "v1.13.1-eksbuild.1" }
  }

  expect_failures = [var.addon_versions]
}
