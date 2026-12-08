data "aws_eip" "nat" {
  count = var.nat_eip_allocation_id == null ? 0 : 1
  id    = var.nat_eip_allocation_id
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = var.cluster_name
  cidr = var.vpc_cidr

  azs = local.azs
  # /20 private subnets — sized for EKS node pools (4096 addresses each)
  private_subnets = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 4, i)]
  # /24 public subnets — NAT gateway only, minimal address space needed
  public_subnets = [for i, az in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 48)]

  enable_nat_gateway   = true
  single_nat_gateway   = true
  reuse_nat_ips        = var.nat_eip_allocation_id != null
  external_nat_ip_ids  = var.nat_eip_allocation_id == null ? [] : [var.nat_eip_allocation_id]
  external_nat_ips     = var.nat_eip_allocation_id == null ? [] : [data.aws_eip.nat[0].public_ip]
  enable_dns_hostnames = true
  enable_dns_support   = true

  # Tags required for EKS internal load balancer discovery
  private_subnet_tags = {
    "kubernetes.io/role/internal-elb"           = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }

  # Public subnets exist only for NAT gateway — no services exposed publicly
  public_subnet_tags = {
    "kubernetes.io/role/elb" = "1"
  }

  tags = var.common_tags
}

# ── Security group shared by all Interface VPC endpoints ──────────────────────

resource "aws_security_group" "vpc_endpoints" {
  name        = "${var.cluster_name}-vpc-endpoints"
  description = "Allow HTTPS from VPC CIDR to Interface VPC endpoints"
  vpc_id      = module.vpc.vpc_id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  # Interface endpoints are ingress-only from the VPC perspective
  egress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.vpc_cidr]
  }

  tags = merge(var.common_tags, { Name = "${var.cluster_name}-vpc-endpoints" })
}

# ── SSM endpoints — bastion Session Manager access ────────────────────────────

resource "aws_vpc_endpoint" "ssm" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ssm"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-ssm" })
}

resource "aws_vpc_endpoint" "ssmmessages" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ssmmessages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-ssmmessages" })
}

resource "aws_vpc_endpoint" "ec2messages" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ec2messages"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-ec2messages" })
}

# ── EKS node endpoints — required for private-endpoint-only cluster ───────────
# These cover the AWS APIs a node touches during bootstrap and image pull. They do
# not replace the NAT gateway: images hosted outside ECR (quay.io, docker.io,
# ghcr.io) still need egress through it.

# AL2023 nodeadm calls ec2:DescribeInstances during init, before kubelet starts.
# Without a reachable EC2 API the call retries indefinitely, so the instance boots
# and looks healthy in the EC2 console while the node never registers with EKS.
resource "aws_vpc_endpoint" "ec2" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ec2"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-ec2" })
}

resource "aws_vpc_endpoint" "ecr_api" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ecr.api"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-ecr-api" })
}

resource "aws_vpc_endpoint" "ecr_dkr" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.ecr.dkr"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-ecr-dkr" })
}

# S3 Gateway endpoint — ECR image layers are stored in S3; required for image pulls
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.aws_region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids
  tags              = merge(var.common_tags, { Name = "${var.cluster_name}-s3" })
}

resource "aws_vpc_endpoint" "eks" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.eks"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-eks" })
}

resource "aws_vpc_endpoint" "sts" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.sts"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-sts" })
}

resource "aws_vpc_endpoint" "logs" {
  vpc_id              = module.vpc.vpc_id
  service_name        = "com.amazonaws.${var.aws_region}.logs"
  vpc_endpoint_type   = "Interface"
  subnet_ids          = module.vpc.private_subnets
  security_group_ids  = [aws_security_group.vpc_endpoints.id]
  private_dns_enabled = true
  tags                = merge(var.common_tags, { Name = "${var.cluster_name}-logs" })
}
