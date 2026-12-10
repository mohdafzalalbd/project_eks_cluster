# Purpose: Display important cluster and network details after apply.

output "shared_vpc_id" {
  description = "Existing VPC owned by Jump Server project."
  value       = data.aws_vpc.shared.id
}

output "private_subnet_1a_id" {
  description = "EKS private subnet in AZ 1a."
  value       = aws_subnet.private_1a.id
}

output "private_subnet_1b_id" {
  description = "EKS private subnet in AZ 1b."
  value       = aws_subnet.private_1b.id
}

output "nat_gateway_id" {
  description = "EKS NAT Gateway ID."
  value       = aws_nat_gateway.main.id
}

output "nat_gateway_public_ip" {
  description = "NAT Gateway Elastic IP."
  value       = aws_eip.nat.public_ip
}

output "cluster_name" {
  description = "EKS cluster name."
  value       = aws_eks_cluster.main.name
}

output "cluster_endpoint" {
  description = "EKS API endpoint."
  value       = aws_eks_cluster.main.endpoint
}

output "cluster_version" {
  description = "Kubernetes version."
  value       = aws_eks_cluster.main.version
}

output "cluster_certificate" {
  description = "Cluster certificate authority data."
  value       = aws_eks_cluster.main.certificate_authority[0].data
  sensitive   = true
}

output "oidc_provider_arn" {
  description = "EKS OIDC provider ARN."
  value       = aws_iam_openid_connect_provider.eks.arn
}

output "node_group_role_arn" {
  description = "Worker node IAM role ARN."
  value       = aws_iam_role.node_group_role.arn
}

output "kubeconfig_command" {
  description = "Command to configure kubectl."
  value       = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region ${var.aws_region}"
}
