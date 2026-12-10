# ============================================================
# variables.tf
# Kaam: Poore project ki reusable settings define karna
# Koi bhi file var.xyz se yahan se value uthaa sakti hai
# ============================================================

# --- PROJECT SETTINGS ---

variable "project_name" {
  # Yeh naam har resource ke tag aur name mein use hoga
  # Jaise: "my-devops-lab-vpc", "my-devops-lab-eks"
  description = "Project ka naam — resources ke naam mein lagega"
  type        = string
  # default nahi diya — terraform.tfvars se aayega
}

variable "environment" {
  # "learning", "dev", "prod" — tags mein use hoga
  description = "Environment type"
  type        = string
  default     = "learning"
}

# --- AWS SETTINGS ---

variable "aws_region" {
  # Kaunse region mein sab banao
  # ap-south-1 = Mumbai
  description = "AWS region jahan resources banenge"
  type        = string
  default     = "ap-south-1"
}

# --- VPC SETTINGS ---

variable "vpc_id" {
  # Pehle se bana hua VPC ka ID
  # networking.tf is ID ko use karega resources attach karne ke liye
  description = "Existing VPC ka ID jisme private subnets banenge"
  type        = string
  # terraform.tfvars mein doge: vpc_id = "vpc-09c90f5618cbd3920"
}

variable "public_subnet_id" {
  # NAT Gateway is public subnet mein banega
  # networking.tf is value ko use karega
  description = "Existing public subnet ka ID (NAT GW yahan banega)"
  type        = string
}

# --- PRIVATE SUBNET SETTINGS ---

variable "private_subnet_1a_cidr" {
  # Private subnet 1 ka IP range
  # Example: "10.0.2.0/24" matlab 10.0.2.1 se 10.0.2.254 tak IPs
  description = "Private subnet 1a ka CIDR block (AZ-a mein)"
  type        = string
  default     = "10.0.2.0/24"
}

variable "private_subnet_1b_cidr" {
  # Private subnet 2 ka IP range — alag AZ mein
  # Dono alag CIDR chahiye — overlap nahi hona chahiye
  description = "Private subnet 1b ka CIDR block (AZ-b mein)"
  type        = string
  default     = "10.0.3.0/24"
}

variable "az_1a" {
  # Availability Zone 1 — Mumbai ka pehla zone
  description = "Pehli Availability Zone"
  type        = string
  default     = "ap-south-1a"
}

variable "az_1b" {
  # Availability Zone 2 — Mumbai ka doosra zone
  # HA ke liye dono alag AZ mein chahiye
  description = "Doosri Availability Zone"
  type        = string
  default     = "ap-south-1b"
}

# --- EKS SETTINGS ---

variable "cluster_name" {
  # EKS cluster ka naam
  # cluster.yaml aur IAM policies mein use hoga
  description = "EKS cluster ka naam"
  type        = string
  default     = "my-devops-lab-eks"
}

variable "eks_version" {
  # Kubernetes version
  # "1.32" currently supported hai
  description = "EKS Kubernetes version"
  type        = string
  default     = "1.32"
}

variable "node_group_min_size" {
  description = "Minimum worker nodes"
  type        = number
  default     = 2
}

variable "node_group_max_size" {
  description = "Maximum worker nodes"
  type        = number
  default     = 6
}

variable "node_group_desired_size" {
  description = "Desired worker nodes"
  type        = number
  default     = 3
}

variable "node_group_min_size" {
  description = "Minimum worker nodes — hamesha itne nodes rahenge"
  type        = number
  # "number" = sirf numbers allowed, string nahi
  default     = 2
}

variable "node_group_max_size" {
  description = "Maximum worker nodes — itne se zyada nahi banenge"
  type        = number
  default     = 6
}

variable "node_group_desired_size" {
  description = "Starting node count — terraform apply pe itne banenge"
  type        = number
  default     = 3
}
