# Plans the module against a mocked AWS provider to pin who owns the NAT gateway's
# Elastic IP. Run from this directory: terraform init -backend=false && terraform test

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
  aws_region            = "us-east-1"
  cluster_name          = "test"
  kubernetes_version    = "1.35"
  platform_zone_id      = "Z000TEST"
  platform_domain       = "platform.example.com"
  vpc_cidr              = "10.0.0.0/16"
  node_instance_type    = "t3.large"
  node_desired_size     = 1
  node_min_size         = 1
  node_max_size         = 1
  common_tags           = {}
  infra_binaries_bucket = "test-bucket"
  proxy_version         = "0.0.0"
}

run "module_owns_eip_by_default" {
  command = plan

  assert {
    condition     = length(module.vpc.nat_ids) == 1
    error_message = "Without nat_eip_allocation_id, the VPC module must create exactly one Elastic IP."
  }
  assert {
    condition     = length(data.aws_eip.nat) == 0
    error_message = "Without nat_eip_allocation_id, the module must not look up an external Elastic IP."
  }
}

run "external_eip_is_reused" {
  command = plan

  variables {
    nat_eip_allocation_id = "eipalloc-0123456789abcdef0"
  }

  override_data {
    target = data.aws_eip.nat[0]
    values = { public_ip = "198.51.100.7" }
  }

  assert {
    condition     = length(module.vpc.nat_ids) == 0
    error_message = "With nat_eip_allocation_id set, the VPC module must not create an Elastic IP."
  }
  assert {
    condition     = tolist(output.nat_public_ips) == tolist(["198.51.100.7"])
    error_message = "nat_public_ips must report the external Elastic IP's public address."
  }
}
