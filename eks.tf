# ============================================================
# eks.tf
# Kaam: EKS Cluster + IAM Roles + OIDC Provider banana
# cluster.yaml ka kaam yeh file karegi
# ============================================================

# ---- IAM ROLE FOR EKS CONTROL PLANE ----
resource "aws_iam_role" "eks_cluster_role" {
  # EKS Control Plane ko AWS services se baat karne ke liye
  # IAM Role chahiye — yeh woh role hai
  name = "${var.project_name}-eks-cluster-role"
  # var.project_name = "my-devops-lab"
  # Result: "my-devops-lab-eks-cluster-role"

  assume_role_policy = jsonencode({
    # "jsonencode" = Terraform ka function
    # HCL object ko JSON string mein convert karta hai
    # AWS IAM ko JSON chahiye — isliye yeh use karte hain
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "eks.amazonaws.com"
        # Sirf EKS service is role ko assume kar sakti hai
        # Koi aur nahi
      }
      Action = "sts:AssumeRole"
      # "sts:AssumeRole" = role ki permissions use karne ki
      # permission
    }]
  })

  tags = {
    Name = "${var.project_name}-eks-cluster-role"
  }
}

resource "aws_iam_role_policy_attachment" "eks_cluster_policy" {
  # Upar banaye role pe AWS ki managed policy attach karo
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  # Yeh AWS ki ready-made policy hai EKS ke liye
  # EC2, ELB, CloudWatch permissions included hain
  role       = aws_iam_role.eks_cluster_role.name
  # aws_iam_role.eks_cluster_role.name = upar banaye role ka naam
  # Terraform automatically pehle role banayega phir attach karega
}

# ---- EKS CLUSTER ----
resource "aws_eks_cluster" "main" {
  name    = var.cluster_name
  # var.cluster_name = "my-devops-lab-eks" (variables.tf se)
  version = var.eks_version
  # var.eks_version = "1.32" (variables.tf se)

  role_arn = aws_iam_role.eks_cluster_role.arn
  # aws_iam_role.eks_cluster_role.arn = upar banaye role ka ARN
  # EKS cluster is role ki permissions use karega

  vpc_config {
    # Cluster kahan banega — network config
    subnet_ids = [
      aws_subnet.private_1a.id,
      aws_subnet.private_1b.id
      # networking.tf mein banaye subnets
      # Terraform automatically networking.tf pehle run karega
    ]

    endpoint_public_access  = true
    # kubectl bahar se access kar sako
    endpoint_private_access = true
    # Worker nodes andar se access kar sakein
  }

  # OIDC ke liye zaroori — pehle cluster banana padega
  depends_on = [
    aws_iam_role_policy_attachment.eks_cluster_policy
    # Pehle IAM policy attach karo, phir cluster banao
  ]

  tags = {
    Name = var.cluster_name
  }
}

# ---- OIDC PROVIDER ----
# OIDC = Pods ko directly IAM roles milti hain
# ALB Controller, EBS CSI Driver ke liye zaroori

data "tls_certificate" "eks" {
  # EKS cluster ka TLS certificate fetch karo
  # OIDC provider banane ke liye certificate chahiye
  url = aws_eks_cluster.main.identity[0].oidc[0].issuer
  # aws_eks_cluster.main.identity[0].oidc[0].issuer
  # = cluster ka OIDC URL
  # [0] = pehla element (list mein hota hai)
}

resource "aws_iam_openid_connect_provider" "eks" {
  # Yeh OIDC Provider banata hai
  # Iske baad pods ko IAM roles mil sakti hain
  client_id_list  = ["sts.amazonaws.com"]
  thumbprint_list = [data.tls_certificate.eks.certificates[0].sha1_fingerprint]
  # Certificate ka fingerprint — security ke liye
  url             = aws_eks_cluster.main.identity[0].oidc[0].issuer
}

