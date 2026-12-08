# eks-demo-egress

Allocates the Elastic IP for eks-demo's single NAT gateway. It lives outside the [cluster root](../clusters/eks-demo/), so destroying and rebuilding the cluster keeps the same outbound IP, and external IP allowlists that pin it keep working.

## What this creates

| Resource | Description |
|----------|-------------|
| `aws_eip.nat` | Elastic IP tagged `Name = <cluster_name>-nat-egress`, with `prevent_destroy` |

The cluster root looks the Elastic IP up by that `Name` tag and attaches it to the NAT gateway. Plan in the cluster root fails until this root is applied.

## Prerequisites

- S3 state bucket provisioned (see [Remote State Bootstrap](../REMOTE_STATE.md))
- Terraform >= 1.11
- AWS credentials with `ec2:AllocateAddress`, `ec2:DescribeAddresses` and `ec2:CreateTags` in the cluster's region

## Usage

Apply once, before the cluster root:

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars — set cflt_keep_until
terraform init
terraform apply
terraform output -raw nat_public_ip
```

`nat_public_ip` is the address to give an external IP allowlist. The cluster root reports the same value as `nat_public_ips`.

## Adopting it on an existing cluster

A cluster built before this root existed has a NAT gateway on an Elastic IP owned by the VPC module. Applying the cluster root after this one replaces that NAT gateway with one on the new Elastic IP, and releases the old one. Node egress (image pulls, external APIs) is cut until the new NAT gateway is available, usually a few minutes. Do it during a planned rebuild, or accept the short outage.

## Destroying

`prevent_destroy` makes `terraform destroy` here fail on purpose: releasing the Elastic IP breaks every allowlist that pins it. Destroying the cluster root never touches it.

To retire the IP, remove the `lifecycle` block, apply, run `terraform destroy`, and remove the IP from any allowlists. AWS bills public IPv4 addresses hourly whether or not they are attached, so keeping it between rebuilds costs the same as using it.
