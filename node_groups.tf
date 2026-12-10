# ============================================================
# node_groups.tf
# Kaam: EKS Worker Nodes (Spot instances) banana
# cluster.yaml ka managedNodeGroups yahan aaya
# ============================================================

# ---- IAM ROLE FOR WORKER NODES ----
resource "aws_iam_role" "node_group_role" {
  # Worker nodes ko AWS services se baat karne ke liye role
  # EC2 instances yeh role assume karenge
  name = "${var.project_name}-node-group-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
        # Sirf EC2 instances (worker nodes) yeh role assume karein
        # EKS control plane nahi — woh alag role hai
      }
      Action = "sts:AssumeRole"
    }]
  })
}

# Teen zaroori policies worker nodes ke liye:
resource "aws_iam_role_policy_attachment" "worker_node_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  # EKS se baat karne ki permission
  role       = aws_iam_role.node_group_role.name
}

resource "aws_iam_role_policy_attachment" "cni_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  # Pods ko VPC IPs assign karne ki permission
  role       = aws_iam_role.node_group_role.name
}

resource "aws_iam_role_policy_attachment" "ecr_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  # ECR se Docker images pull karne ki permission
  role       = aws_iam_role.node_group_role.name
}

resource "aws_iam_role_policy_attachment" "ssm_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
  # SSM Session Manager — SSH ki jagah secure access
  role       = aws_iam_role.node_group_role.name
}

# ---- SPOT NODE GROUP ----
resource "aws_eks_node_group" "spot" {
  cluster_name    = aws_eks_cluster.main.name
  # aws_eks_cluster.main.name = eks.tf mein banaye cluster ka naam
  # Terraform pehle cluster banayega phir node group

  node_group_name = "${var.project_name}-spot-ng"
  node_role_arn   = aws_iam_role.node_group_role.arn
  # upar banaye node role ka ARN

  subnet_ids = [
    aws_subnet.private_1a.id,
    aws_subnet.private_1b.id
    # networking.tf se — private subnets mein nodes banenge
  ]

  # ---- SPOT INSTANCE CONFIG ----
  capacity_type  = "SPOT"
  # "SPOT" = Spot instances — 60-80% sasta!
  # "ON_DEMAND" = normal pricing

  instance_types = ["t3.medium", "t3a.medium", "t3.large"]
  # Multiple types = better Spot availability
  # Ek nahi mila toh doosra try karega

  # ---- NODE COUNT ----
  scaling_config {
    min_size     = var.node_group_min_size
    max_size     = var.node_group_max_size
    desired_size = var.node_group_desired_size
    # Ek jagah change karo (tfvars mein) — sab jagah update min=2, desired=3, max=6
    # Autoscaler in limits mein scale karega
  }

  # ---- STORAGE ----
  disk_size = 20
  # Har node = 20GB gp2 disk
  # Note: Terraform aws_eks_node_group mein
  # volumeType directly set nahi hota
  # Launch Template se gp3 set kar sakte hain (advanced)

  # ---- NODE LABELS ----
  labels = {
    role = "worker"
    type = "spot"
    # kubectl get nodes --show-labels se dikhenge
  }

  # ---- UPDATE CONFIG ----
  update_config {
    max_unavailable = 1
    # Update ke time max 1 node band ho sakta hai
    # Baaki nodes available rahenge
  }

  depends_on = [
    aws_iam_role_policy_attachment.worker_node_policy,
    aws_iam_role_policy_attachment.cni_policy,
    aws_iam_role_policy_attachment.ecr_policy,
    # Pehle saari policies attach karo
    # Phir node group banao
  ]

  tags = {
    Name = "${var.project_name}-spot-node"
  }
}

