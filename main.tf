# ============================================================
# main.tf
# Kaam: Terraform aur AWS Provider ko configure karna
# Yeh sabse pehle run hoti hai — baaki files iske baad
# ============================================================

# Terraform ka configuration block
terraform {
  required_version = ">= 1.0"
  # Matlab: Terraform version 1.0 ya usse upar chahiye

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      # "hashicorp/aws" = official AWS provider
      # Terraform is plugin ko download karega
      version = "~> 5.0"
      # "~> 5.0" matlab: 5.x koi bhi version chalega
      # lekin 6.0 nahi chalega (breaking changes se bachao)
    }
  }
}

# AWS Provider configure karo
provider "aws" {
  region = var.aws_region
  # var.aws_region = variables.tf se aa raha hai
  # terraform.tfvars mein "ap-south-1" diya tha
  # Matlab: sab resources Mumbai mein banenge

  # Har resource pe automatically yeh tags lagenge
  default_tags {
    tags = {
      Project     = var.project_name
      # var.project_name = "my-devops-lab" (tfvars se)
      Environment = var.environment
      # var.environment = "learning" (tfvars se)
      ManagedBy   = "Terraform"
      # Yeh hardcoded hai — hamesha "Terraform" rahega
    }
  }
}

