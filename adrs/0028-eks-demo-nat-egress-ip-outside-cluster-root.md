# 28. eks-demo's NAT Egress IP Lives Outside the Cluster Root

Date: 2026-12-08

## Status

Accepted.

## Context

eks-demo sends all outbound traffic through one NAT gateway (`terraform/modules/eks-cluster/vpc.tf`). The `terraform-aws-modules/vpc/aws` module created that gateway's Elastic IP inside the cluster root's state, so every `terraform destroy` released it, and every rebuild came back on a new public IP.

That was fine while nothing outside the cluster cared about the address. The SQL Assistant on Vertex AI ([#589](https://github.com/osowski/confluent-platform-gitops/issues/589)) changes this: the API sits behind an external IP allowlist, and the allowlist has to name the cluster's egress IP. With a module-owned Elastic IP, a routine rebuild would silently break the allowlist, and Vertex calls would fail with nothing in this repository having changed.

The repository rebuilds eks-demo as a normal operation (trial-license resets, teardown and rebuild instead of live migrations), so the IP has to outlive the cluster.

## Decision

The Elastic IP is allocated in its own Terraform root, `terraform/eks-demo-egress/`, the same way `terraform/dns-bootstrap/` holds the Route53 zones that outlive the cluster.

- `eks-demo-egress` owns one `aws_eip`, tagged `Name = <cluster_name>-nat-egress`, with `lifecycle { prevent_destroy = true }`. Its state is `eks-demo-egress/terraform.tfstate`.
- `terraform/clusters/eks-demo` looks the Elastic IP up with `data "aws_eip"` by that tag and passes its allocation ID to the module. No allocation ID or address is committed.
- `terraform/modules/eks-cluster` takes an optional `nat_eip_allocation_id`. When it's set, the VPC module reuses that Elastic IP (`reuse_nat_ips`, `external_nat_ip_ids`, `external_nat_ips`); when it's null, the module creates its own, as before.
- Both the egress root (`nat_public_ip`) and the cluster root (`nat_public_ips`) output the address, so the value for an allowlist comes from `terraform output`.

### Alternatives considered

- **Keep the Elastic IP in the cluster root with `prevent_destroy`.** `terraform destroy` on the cluster would then fail every time, and the documented teardown depends on it succeeding.
- **Keep it in the cluster root and `terraform state rm` it before each destroy.** This depends on a manual step that's easy to forget, and the next apply would try to create a second Elastic IP.
- **Allowlist the whole AWS region's ranges, or update the allowlist after each rebuild.** The first is far too broad; the second turns every rebuild into a request to the allowlist's owners.

## Consequences

**Positive:**

- Destroying and rebuilding eks-demo keeps the same outbound IP, so external allowlists keep working.
- The cluster root's destroy path is unchanged.
- Other callers of the `eks-cluster` module are unaffected unless they set `nat_eip_allocation_id`.

**Negative / constraints:**

- One more root to apply, once, before the cluster root. A cluster root plan fails until the Elastic IP exists.
- Adopting the Elastic IP on an existing cluster replaces the NAT gateway. Node egress stops until the new gateway is available, usually a few minutes.
- The Elastic IP is billed between rebuilds. AWS bills public IPv4 hourly whether or not it's attached, so this costs no more than a running cluster.
- Retiring the IP is deliberate: remove the `lifecycle` block, destroy the root, and remove the IP from every allowlist.

## Related

- [#593](https://github.com/osowski/confluent-platform-gitops/issues/593)
- [#589](https://github.com/osowski/confluent-platform-gitops/issues/589)
- [ADR-0005](0005-terraform-argocd-cluster-provisioning-split.md), [ADR-0006](0006-terraform-remote-state-module-structure.md)
- [eks-demo-egress README](../terraform/eks-demo-egress/README.md)
