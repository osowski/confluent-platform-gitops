variable "aws_region" {
  description = "AWS region for the deployment — used to construct VPC endpoint service names"
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name — used as a prefix for all named resources"
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
}

variable "platform_zone_id" {
  description = "Route53 zone ID for the platform subdomain — from dns-bootstrap output"
  type        = string
}

variable "platform_domain" {
  description = "Platform domain (e.g. platform.dspdemos.com)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
}

variable "nat_gateway_az" {
  description = "Availability zone to place the single NAT gateway in. Defaults to the first endpoint-capable AZ in the region. Set this when that AZ is at its NAT gateway quota (L-FE5A380F, 20 per AZ) — CreateNatGateway fails there and leaves the private subnets without a default route."
  type        = string
  default     = null
}

variable "node_instance_type" {
  description = "EC2 instance type for EKS managed node group workers"
  type        = string
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
}

variable "node_max_size" {
  description = "Maximum number of worker nodes"
  type        = number
}

variable "gpu_node_group_enabled" {
  description = "Create a single-node GPU managed node group (label accelerator=nvidia, taint nvidia.com/gpu=present:NoSchedule) for GPU workloads such as Ollama"
  type        = bool
  default     = false
}

variable "gpu_node_instance_type" {
  description = "EC2 instance type for the GPU node group — only used when gpu_node_group_enabled is true"
  type        = string
  default     = "g4dn.xlarge"
}

variable "common_tags" {
  description = "Tags applied to all resources — provider default_tags adds cflt_keep_until on top of these"
  type        = map(string)
}

variable "infra_binaries_bucket" {
  description = "S3 bucket containing pre-built infrastructure binaries (e.g. 3proxy). Must be accessible via the VPC S3 Gateway endpoint."
  type        = string
}

variable "proxy_version" {
  description = "3proxy version to download from S3 — must match the binary uploaded to infra_binaries_bucket/binaries/3proxy-<version>-linux-x86_64"
  type        = string
  default     = "0.9.6"
}

variable "nat_eip_allocation_id" {
  description = "Allocation ID of an existing Elastic IP for the single NAT gateway, managed outside this module so the egress IP survives cluster rebuilds. When null, the VPC module creates and owns the Elastic IP, and it changes on every rebuild."
  type        = string
  default     = null
}

variable "bastion_ami_id" {
  description = "AMI for the bastion. When null, the latest Amazon Linux 2023 AMI is looked up on every plan, so a newly published AMI replaces the bastion and drops the SOCKS5 tunnel."
  type        = string
  default     = null
}

variable "node_ami_release_version" {
  description = "EKS AMI release version (for example 1.35.9-20261031) for every managed node group. When null, each group uses the latest release for kubernetes_version, so a newly published release rolls its nodes."
  type        = string
  default     = null
}

variable "gpu_node_ami_release_version" {
  description = "AMI release version for the GPU node group only. The NVIDIA AMI is published separately from the standard AMI. When null, the GPU group follows node_ami_release_version."
  type        = string
  default     = null
}

variable "addon_versions" {
  description = "Version per EKS add-on (vpc-cni, kube-proxy, coredns), for example { coredns = \"v1.13.1-eksbuild.1\" }. An add-on not named here uses the latest version for kubernetes_version."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for name in keys(var.addon_versions) : contains(["vpc-cni", "kube-proxy", "coredns"], name)])
    error_message = "addon_versions keys must be vpc-cni, kube-proxy or coredns."
  }
}
