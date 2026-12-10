# Purpose: Manage the EKS API HTTPS ingress rule for the existing Jump Server.
# How it works: Allows TCP 443 from the Jump Server security group to the EKS cluster security group.
# Invoked by: Terraform apply for the EKS infrastructure project.

resource "aws_vpc_security_group_ingress_rule" "jump_to_eks_api" {
  security_group_id = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id

  referenced_security_group_id = var.jump_server_security_group_id

  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}
