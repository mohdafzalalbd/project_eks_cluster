# Purpose: Define all configurable inputs for the EKS infrastructure.

variable "project_name" {
  description = "Project/resource name prefix."
  type        = string
  default     = "my-devops-lab"
}

variable "environment" {
  description = "Environment tag."
  type        = string
  default     = "learning"
}

variable "owner" {
  description = "Owner/team tag."
  type        = string
  default     = "platform-team"
}

variable "aws_region" {
  description = "AWS region. Must match the existing VPC region."
  type        = string
  default     = "ap-south-1"
}

variable "vpc_id" {
  description = "Existing VPC ID owned by the Jump Server project."
  type        = string

  validation {
    condition     = can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "Provide a valid VPC ID."
  }
}

variable "public_subnet_id" {
  description = "Existing public subnet ID owned by the Jump Server project."
  type        = string

  validation {
    condition     = can(regex("^subnet-[0-9a-f]+$", var.public_subnet_id))
    error_message = "Provide a valid subnet ID."
  }
}

variable "private_subnet_1a_cidr" {
  description = "Unused private subnet CIDR in AZ 1a."
  type        = string
  default     = "10.0.2.0/24"
}

variable "private_subnet_1b_cidr" {
  description = "Unused private subnet CIDR in AZ 1b."
  type        = string
  default     = "10.0.3.0/24"
}

variable "az_1a" {
  description = "First Availability Zone."
  type        = string
  default     = "ap-south-1a"
}

variable "az_1b" {
  description = "Second Availability Zone."
  type        = string
  default     = "ap-south-1b"
}

variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
  default     = "my-devops-lab-eks"
}

variable "eks_version" {
  description = "Kubernetes version supported in the selected region."
  type        = string
  default     = "1.36"
}

variable "eks_public_access_cidrs" {
  description = "Trusted public IPv4 CIDRs allowed to access the EKS API."
  type        = list(string)

  validation {
    condition = (
      length(var.eks_public_access_cidrs) > 0 &&
      alltrue([
        for cidr in var.eks_public_access_cidrs :
        can(cidrhost(cidr, 0))
      ])
    )
    error_message = "Provide a valid public CIDR, preferably your IP with /32."
  }
}

variable "cluster_enabled_log_types" {
  description = "EKS control plane log types. Empty list disables log delivery."
  type        = list(string)
  default     = []
}

variable "node_instance_types" {
  description = "Spot instance types for EKS workers."
  type        = list(string)
  default     = ["t3.medium", "t3a.medium"]
}

variable "node_disk_size" {
  description = "Worker root EBS disk size in GiB."
  type        = number
  default     = 20
}

variable "node_group_min_size" {
  description = "Minimum worker node count."
  type        = number
  default     = 2
}

variable "node_group_max_size" {
  description = "Maximum worker node count."
  type        = number
  default     = 3
}

variable "node_group_desired_size" {
  description = "Desired worker node count."
  type        = number
  default     = 2
}

variable "jump_server_security_group_id" {
  description = "Existing Jump Server security group allowed to access the EKS API"
  type        = string
}
