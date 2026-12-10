# ============================================================
# networking.tf
# Kaam: Private subnets, NAT Gateway, Route Table banana
# Yeh file var.xyz se variables.tf se values leti hai
# Aur resource.xyz.id se ek resource doosre ko call karta hai
# ============================================================

# ---- PRIVATE SUBNET 1A ----
resource "aws_subnet" "private_1a" {
  # "aws_subnet" = AWS ka resource type (Terraform jaanta hai)
  # "private_1a" = humara local naam — SIRF is file mein use hoga
  # Doosri jagah call karenge: aws_subnet.private_1a.id

  vpc_id = var.vpc_id
  # var.vpc_id = variables.tf se → terraform.tfvars se = "vpc-09c90f5618cbd3920"
  # Matlab: is VPC ke andar subnet banao

  cidr_block = var.private_subnet_1a_cidr
  # var.private_subnet_1a_cidr = "10.0.2.0/24" (variables.tf default)

  availability_zone = var.az_1a
  # var.az_1a = "ap-south-1a" (variables.tf default)

  # EKS worker nodes private mein honge — public IP nahi chahiye
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-subnet-1a"
    # "${var.project_name}" = string interpolation
    # var.project_name = "my-devops-lab"
    # Result: "my-devops-lab-private-subnet-1a"

    # EKS ke liye zaroori tags — ALB controller inhe dhundhta hai
    "kubernetes.io/role/internal-elb"             = "1"
    "kubernetes.io/cluster/${var.cluster_name}"   = "shared"
    # var.cluster_name = "my-devops-lab-eks"
    # Result: "kubernetes.io/cluster/my-devops-lab-eks" = "shared"
  }
}

# ---- PRIVATE SUBNET 1B ----
resource "aws_subnet" "private_1b" {
  # Bilkul private_1a jaisa — sirf AZ aur CIDR alag

  vpc_id            = var.vpc_id
  cidr_block        = var.private_subnet_1b_cidr
  # var.private_subnet_1b_cidr = "10.0.3.0/24"
  availability_zone = var.az_1b
  # var.az_1b = "ap-south-1b"

  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-subnet-1b"
    "kubernetes.io/role/internal-elb"           = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }
}

# ---- ELASTIC IP (NAT Gateway ke liye) ----
resource "aws_eip" "nat" {
  # NAT Gateway ko ek fixed public IP chahiye
  # Yeh EIP woh IP provide karta hai

  domain = "vpc"
  # "vpc" = modern way, "classic" deprecated hai

  tags = {
    Name = "${var.project_name}-nat-eip"
  }

  # IMPORTANT: Pehle IGW hona chahiye
  # depends_on se Terraform ko batate hain ki pehle kya banao
  depends_on = [data.aws_internet_gateway.existing]
  # data.aws_internet_gateway.existing = neeche define kiya hai
}

# ---- EXISTING IGW DHUNDHO ----
data "aws_internet_gateway" "existing" {
  # "data" block = existing resource dhundho, banao mat
  # Humara IGW pehle se bana hua hai — sirf reference chahiye

  filter {
    name   = "attachment.vpc-id"
    values = [var.vpc_id]
    # Is VPC se attached IGW dhundho
  }
}

# ---- NAT GATEWAY ----
resource "aws_nat_gateway" "main" {
  # Private subnets ka internet access NAT GW se hoga
  # Worker nodes updates/pulls ke liye internet chahiye

  allocation_id = aws_eip.nat.id
  # aws_eip.nat.id = upar banaye EIP ka ID
  # Yahan Terraform automatically EIP pehle banayega
  # Kyunki is resource ko EIP ki zaroorat hai

  subnet_id = var.public_subnet_id
  # var.public_subnet_id = "subnet-0a81e5358735e8f34" (tfvars se)
  # NAT GW hamesha PUBLIC subnet mein banega!

  tags = {
    Name = "${var.project_name}-nat-gateway"
  }

  depends_on = [aws_eip.nat]
  # Pehle EIP banao, phir NAT GW
}

# ---- PRIVATE ROUTE TABLE ----
resource "aws_route_table" "private" {
  # Private subnets ke liye routing rules

  vpc_id = var.vpc_id

  route {
    cidr_block     = "0.0.0.0/0"
    # "0.0.0.0/0" = koi bhi internet traffic
    nat_gateway_id = aws_nat_gateway.main.id
    # aws_nat_gateway.main.id = upar banaye NAT GW ka ID
    # Matlab: internet traffic → NAT GW se jaao
  }

  tags = {
    Name = "${var.project_name}-private-rt"
  }
}

# ---- ROUTE TABLE ASSOCIATIONS ----
resource "aws_route_table_association" "private_1a" {
  # Private subnet 1a ko private route table se jodo

  subnet_id      = aws_subnet.private_1a.id
  # aws_subnet.private_1a.id = upar banaye subnet ka ID
  # Yeh "reference" hai — Terraform automatically order samjhega

  route_table_id = aws_route_table.private.id
  # aws_route_table.private.id = upar banaye route table ka ID
}

resource "aws_route_table_association" "private_1b" {
  # Private subnet 1b ko bhi same route table se jodo

  subnet_id      = aws_subnet.private_1b.id
  route_table_id = aws_route_table.private.id
}

