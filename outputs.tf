# ============================================================
# outputs.tf
# Kaam: terraform apply ke baad important values print karna
# Networking + EKS dono ke outputs yahan hain
# ============================================================

# ---- NETWORKING OUTPUTS ----

output "private_subnet_1a_id" {
  description = "Private Subnet 1a ka ID"
  value       = aws_subnet.private_1a.id
  # aws_subnet.private_1a = networking.tf mein banaya
}

output "private_subnet_1b_id" {
  description = "Private Subnet 1b ka ID"
  value       = aws_subnet.private_1b.id
}

output "nat_gateway_id" {
  description = "NAT Gateway ka ID"
  value       = aws_nat_gateway.main.id
}

output "nat_gateway_public_ip" {
  description = "NAT Gateway ka Public IP"
  value       = aws_eip.nat.public_ip
}

# ---- EKS OUTPUTS ----

output "cluster_name" {
  description = "EKS Cluster ka naam"
  value       = aws_eks_cluster.main.name
  # aws_eks_cluster.main = eks.tf mein banaya
}

output "cluster_endpoint" {
  description = "EKS API Server ka URL — kubectl is se baat karta hai"
  value       = aws_eks_cluster.main.endpoint
  # Example: https://XXXXX.gr7.ap-south-1.eks.amazonaws.com
}

output "cluster_version" {
  description = "Kubernetes version"
  value       = aws_eks_cluster.main.version
}

output "cluster_certificate" {
  description = "Cluster ka CA certificate — kubectl authentication ke liye"
  value       = aws_eks_cluster.main.certificate_authority[0].data
  # [0] = pehla element — list mein hota hai
  sensitive   = true
  # "sensitive = true" = terminal pe print nahi hoga
  # Security ke liye — certificate expose nahi hona chahiye
}

output "oidc_provider_arn" {
  description = "OIDC Provider ARN — IAM roles for pods ke liye"
  value       = aws_iam_openid_connect_provider.eks.arn
  # aws_iam_openid_connect_provider.eks = eks.tf mein banaya
}

output "node_group_role_arn" {
  description = "Worker Node IAM Role ARN"
  value       = aws_iam_role.node_group_role.arn
  # aws_iam_role.node_group_role = node_groups.tf mein banaya
}

# ---- KUBECONFIG COMMAND ----

output "kubeconfig_command" {
  description = "Yeh command run karo kubectl connect karne ke liye"
  value = "aws eks update-kubeconfig --name ${aws_eks_cluster.main.name} --region ${var.aws_region}"
  # terraform apply ke baad yeh exact command copy karke run karo!
  # Example output:
  # aws eks update-kubeconfig --name my-devops-lab-eks --region ap-south-1
}

