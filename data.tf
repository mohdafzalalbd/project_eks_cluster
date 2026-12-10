# Purpose: Read network resources owned by the Jump Server project.
# These data sources are read-only. This project does not own the VPC.

data "aws_vpc" "shared" {
  id = var.vpc_id
}

data "aws_subnet" "public" {
  id = var.public_subnet_id
}

data "aws_internet_gateway" "existing" {
  filter {
    name   = "attachment.vpc-id"
    values = [data.aws_vpc.shared.id]
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

# Safety check: Ensure the existing public subnet belongs to the configured VPC.
check "public_subnet_vpc" {
  assert {
    condition = (
      data.aws_subnet.public.vpc_id == data.aws_vpc.shared.id
    )
    error_message = "The provided public subnet does not belong to the configured VPC."
  }
}
