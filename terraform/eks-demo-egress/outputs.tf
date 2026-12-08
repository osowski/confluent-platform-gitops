output "nat_eip_allocation_id" {
  description = "Allocation ID of the NAT gateway Elastic IP"
  value       = aws_eip.nat.allocation_id
}

output "nat_public_ip" {
  description = "Public IP the cluster's outbound traffic leaves from — the value to put in external IP allowlists"
  value       = aws_eip.nat.public_ip
}
