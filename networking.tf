# Purpose: Create EKS private networking inside the existing Jump Server VPC.
# This project owns private subnets, NAT, EIP and private routes.
# It does not own the VPC, public subnet or Internet Gateway.

resource "aws_subnet" "private_1a" {
  vpc_id                  = data.aws_vpc.shared.id
  cidr_block              = var.private_subnet_1a_cidr
  availability_zone       = var.az_1a
  map_public_ip_on_launch = false

  tags = {
    Name                                        = "${var.project_name}-private-subnet-1a"
    "kubernetes.io/role/internal-elb"           = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }
}

resource "aws_subnet" "private_1b" {
  vpc_id                  = data.aws_vpc.shared.id
  cidr_block              = var.private_subnet_1b_cidr
  availability_zone       = var.az_1b
  map_public_ip_on_launch = false

  tags = {
    Name                                        = "${var.project_name}-private-subnet-1b"
    "kubernetes.io/role/internal-elb"           = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }
}

# Tag the existing public subnet for internet-facing Kubernetes load balancers.
resource "aws_ec2_tag" "public_subnet_cluster" {
  resource_id = data.aws_subnet.public.id
  key         = "kubernetes.io/cluster/${var.cluster_name}"
  value       = "shared"
}

resource "aws_ec2_tag" "public_subnet_elb" {
  resource_id = data.aws_subnet.public.id
  key         = "kubernetes.io/role/elb"
  value       = "1"
}

resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "${var.project_name}-nat-eip"
  }

  depends_on = [data.aws_internet_gateway.existing]
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = data.aws_subnet.public.id

  tags = {
    Name = "${var.project_name}-nat-gateway"
  }

  depends_on = [data.aws_internet_gateway.existing]
}

resource "aws_route_table" "private" {
  vpc_id = data.aws_vpc.shared.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

resource "aws_route_table_association" "private_1a" {
  subnet_id      = aws_subnet.private_1a.id
  route_table_id = aws_route_table.private.id
}

resource "aws_route_table_association" "private_1b" {
  subnet_id      = aws_subnet.private_1b.id
  route_table_id = aws_route_table.private.id
}
