variable "aws_region" {
  description = "AWS region for the deployment"
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "EKS cluster name — used as a prefix for all named resources"
  type        = string
  default     = "eks-demo"
}

variable "kubernetes_version" {
  description = "Kubernetes version for the EKS cluster"
  type        = string
  default     = "1.35"
}

variable "platform_zone_id" {
  description = "Route53 zone ID for the platform subdomain — from dns-bootstrap output"
  type        = string
}

variable "platform_domain" {
  description = "Platform domain (e.g. platform.dspdemos.com)"
  type        = string
  default     = "platform.dspdemos.com"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "nat_gateway_az" {
  description = "Availability zone to place the single NAT gateway in. Leave unset to use the first endpoint-capable AZ in the region; set it when that AZ is at its NAT gateway quota (L-FE5A380F, 20 per AZ)."
  type        = string
  default     = null
}

variable "node_instance_type" {
  description = "EC2 instance type for EKS managed node group workers"
  type        = string
  default     = "t3.2xlarge"
}

variable "node_desired_size" {
  description = "Desired number of worker nodes"
  type        = number
  default     = 4
}

variable "node_min_size" {
  description = "Minimum number of worker nodes"
  type        = number
  default     = 4
}

variable "node_max_size" {
  description = "Maximum number of worker nodes — the ceiling the cluster autoscaler scales the workers-v2 node group to"
  type        = number
  default     = 10
}

variable "gpu_node_group_enabled" {
  description = "Create a single-node GPU managed node group (label accelerator=nvidia, taint nvidia.com/gpu=present:NoSchedule). Required by the device-trust-mesh demo for Ollama."
  type        = bool
  default     = false
}

variable "gpu_node_instance_type" {
  description = "EC2 instance type for the GPU node group — only used when gpu_node_group_enabled is true"
  type        = string
  default     = "g4dn.xlarge"
}

variable "common_tags" {
  description = "Confluent mandatory tags applied to all resources"
  type        = map(string)
  default = {
    cflt_environment = "devel"
    cflt_partition   = "onprem"
    cflt_service     = "osowski/confluent-platform-gitops"
    cflt_managed_by  = "terraform"
    cflt_managed_id  = "osowski/confluent-platform-gitops"
    cflt_protected   = "false"
  }
}

variable "cflt_keep_until" {
  description = "Static expiry date tag applied to all resources (YYYY-MM-DD). Set to a date at least one year out. Must be set explicitly — no default — to prevent plan drift from computed timestamps."
  type        = string
}

variable "infra_binaries_bucket" {
  description = "S3 bucket containing pre-built infrastructure binaries for bastion bootstrap"
  type        = string
  default     = "confluent-platform-gitops-tfstate"
}

variable "proxy_version" {
  description = "3proxy version to download at bastion boot — must match the binary at infra_binaries_bucket/binaries/3proxy-<version>-linux-x86_64"
  type        = string
  default     = "0.9.6"
}

# Version pins. Each one keeps a plan from picking up whatever AWS published since
# the last apply. Bump them deliberately, in a planned window (README: "Updating
# pinned versions"). A kubernetes_version bump needs matching node and add-on pins.

variable "bastion_ami_id" {
  description = "Bastion AMI (Amazon Linux 2023). A change replaces the bastion, which drops the SOCKS5 tunnel and changes bastion_instance_id. null looks up the latest AMI on every plan."
  type        = string
  default     = "ami-07c1b6f58fb89ce9f"
}

variable "node_ami_release_version" {
  description = "EKS AMI release version for every managed node group. A change rolls the nodes. null uses the latest release for kubernetes_version."
  type        = string
  default     = "1.35.9-20261031"
}

variable "gpu_node_ami_release_version" {
  description = "AMI release version for the GPU node group (NVIDIA AMI) only. null follows node_ami_release_version."
  type        = string
  default     = null
}

variable "addon_versions" {
  description = "Version per EKS add-on (vpc-cni, kube-proxy, coredns). An add-on left out uses the latest version for kubernetes_version."
  type        = map(string)
  default = {
    vpc-cni    = "v1.23.2-eksbuild.8"
    kube-proxy = "v1.35.3-eksbuild.64"
    coredns    = "v1.14.7-eksbuild.28"
  }
}
