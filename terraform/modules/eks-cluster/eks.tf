locals {
  # GPU node group (Ollama). The NVIDIA AMI ships the driver; the taint keeps
  # non-GPU pods off the node and the label lets GPU workloads select it.
  # Pinned to one node — the cluster autoscaler never scales it.
  gpu_node_group = {
    gpu = {
      instance_types = [var.gpu_node_instance_type]
      min_size       = 1
      max_size       = 1
      desired_size   = 1

      ami_type = "AL2023_x86_64_NVIDIA"

      ami_release_version            = local.gpu_node_ami_release_version
      use_latest_ami_release_version = local.gpu_node_ami_release_version == null

      labels = {
        accelerator = "nvidia"
      }

      taints = {
        gpu = {
          key    = "nvidia.com/gpu"
          value  = "present"
          effect = "NO_SCHEDULE"
        }
      }

      block_device_mappings = {
        xvda = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = 100
            volume_type           = "gp3"
            delete_on_termination = true
            encrypted             = true
          }
        }
      }
    }
  }

  # null keeps the latest release; coalesce fails when both are null.
  gpu_node_ami_release_version = try(coalesce(var.gpu_node_ami_release_version, var.node_ami_release_version), null)

  # The cluster autoscaler scales workers-v2 between node_min_size and node_max_size.
  # EKS tags each managed node group's ASG for autoscaler auto-discovery.
  eks_managed_node_groups = merge(
    {
      workers-v2 = {
        instance_types = [var.node_instance_type]
        min_size       = var.node_min_size
        max_size       = var.node_max_size
        desired_size   = var.node_desired_size

        ami_type = "AL2023_x86_64_STANDARD"

        ami_release_version            = var.node_ami_release_version
        use_latest_ami_release_version = var.node_ami_release_version == null

        # 20 GiB default fills rapidly under Confluent Platform image pulls + ephemeral storage.
        block_device_mappings = {
          xvda = {
            device_name = "/dev/xvda"
            ebs = {
              volume_size           = 100
              volume_type           = "gp3"
              delete_on_termination = true
              encrypted             = true
            }
          }
        }
      }
    },
    { for name, group in local.gpu_node_group : name => group if var.gpu_node_group_enabled }
  )

  # Core add-ons: vpc-cni and kube-proxy must be installed before nodes join
  # (before_compute = true) or nodes will have no CNI and pods will never schedule.
  # An add-on named in addon_versions is pinned; the others take the latest
  # version for kubernetes_version.
  eks_addons = {
    for name, before_compute in { vpc-cni = true, kube-proxy = false, coredns = false } : name => {
      before_compute                      = before_compute
      addon_version                       = lookup(var.addon_versions, name, null)
      most_recent                         = !contains(keys(var.addon_versions), name)
    }
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 21.0"

  name               = var.cluster_name
  kubernetes_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  # Private-only API — no public endpoint; access is via SSM+SOCKS5 bastion
  endpoint_public_access  = false
  endpoint_private_access = true

  # KMS encryption disabled — demo cluster is destroyed and recreated frequently;
  # a pending-deletion KMS key blocks re-provisioning within the default 10-day window.
  # Enable create_kms_key = true and set encryption_config for production clusters.
  create_kms_key    = false
  encryption_config = null

  # Control plane log types — explicit to document the monitoring posture.
  # Critical for a private cluster where CloudWatch is the primary debug path.
  enabled_log_types = ["audit", "api", "authenticator", "controllerManager", "scheduler"]

  # STANDARD lets AWS force a control-plane upgrade at end of standard support
  # (~14 months). EXTENDED costs extra; demo clusters have no reason to use it.
  upgrade_policy = {
    support_type = "STANDARD"
  }

  addons = local.eks_addons

  # IRSA — required for pod IAM (external-dns, cert-manager, aws-load-balancer-controller)
  enable_irsa = true

  # Grant the Terraform caller cluster-admin via access entry so post-apply kubectl works
  enable_cluster_creator_admin_permissions = true

  eks_managed_node_groups = local.eks_managed_node_groups

  tags = var.common_tags
}

# Allow the bastion's SOCKS5 proxy to reach the private EKS API endpoint.
# Without this rule the cluster security group silently drops the traffic,
# and kubectl through the tunnel gets "connection refused" from 3proxy.
resource "aws_security_group_rule" "bastion_to_eks_api" {
  type                     = "ingress"
  from_port                = 443
  to_port                  = 443
  protocol                 = "tcp"
  source_security_group_id = aws_security_group.bastion.id
  security_group_id        = module.eks.cluster_security_group_id
  description              = "Bastion SOCKS5 proxy to EKS API"
}
