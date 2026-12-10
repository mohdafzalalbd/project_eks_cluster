# ============================================================
# addons.tf
# Kaam: EKS ke zaroori plugins install karna
# cluster.yaml ka "addons" section yahan aaya
# ============================================================

resource "aws_eks_addon" "vpc_cni" {
  # VPC CNI = pods ko real VPC IPs milte hain
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "vpc-cni"
  # "vpc-cni" = exact addon name — AWS ka fixed naam hai

  resolve_conflicts_on_create = "OVERWRITE"
  # Agar pehle se koi config hai toh overwrite karo

  depends_on = [aws_eks_node_group.spot]
  # Pehle nodes banao, phir addons install karo
}

resource "aws_eks_addon" "coredns" {
  # CoreDNS = Kubernetes internal DNS
  # Service names resolve karta hai
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "coredns"

  resolve_conflicts_on_create = "OVERWRITE"
  depends_on   = [aws_eks_node_group.spot]
  # CoreDNS ko nodes chahiye run karne ke liye
}

resource "aws_eks_addon" "kube_proxy" {
  # kube-proxy = network traffic routing
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "kube-proxy"

  resolve_conflicts_on_create = "OVERWRITE"
  depends_on   = [aws_eks_node_group.spot]
}

resource "aws_eks_addon" "ebs_csi_driver" {
  # EBS CSI Driver = PersistentVolumes ke liye
  # Database pods ko disk chahiye — yeh provide karta hai
  cluster_name = aws_eks_cluster.main.name
  addon_name   = "aws-ebs-csi-driver"

  resolve_conflicts_on_create = "OVERWRITE"
  depends_on   = [aws_eks_node_group.spot]
}

