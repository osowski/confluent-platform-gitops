variable "aws_region" {
  description = "AWS region of the cluster the Elastic IP is for. Elastic IPs are regional, so this must match the cluster root's aws_region."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name" {
  description = "Cluster the Elastic IP is for. The cluster root looks the Elastic IP up by the Name tag <cluster_name>-nat-egress."
  type        = string
  default     = "eks-demo"
}

variable "cflt_keep_until" {
  description = "Static expiry date tag applied to all resources (YYYY-MM-DD). Set to a date at least one year out. Must be set explicitly — no default — to prevent plan drift from computed timestamps."
  type        = string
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
