# 1. Virtual Private Cloud
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "project-vpc"
  }
}

# 2. Public subnet
resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.subnet_cidr
  map_public_ip_on_launch = true

  tags = {
    Name = "project-public-subnet"
  }
}

# 3. Internet gateway
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "project-internet-gateway"
  }
}

# 4. Route table: send internet-bound traffic to the internet gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "project-public-route-table"
  }
}

# Associate the route table with the public subnet
resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# 5. Allow SSH only from the IP address you provide
resource "aws_security_group" "ec2" {
  name        = "ec2-ssh"
  description = "Allow SSH from the configured IP address"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from your IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "ec2-security-group"
  }
}

# 6. Register your existing local SSH public key with AWS
resource "aws_key_pair" "main" {
  key_name   = "terra-key"
  public_key = file("${path.module}/terraform-aws-key.pub")
}

# 7. Create an Ubuntu EC2 instance
resource "aws_instance" "server" {
  ami                         = "ami-048c1a9eb63a67eed" # Ubuntu 24.04 LTS amd64, ap-south-1
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.ec2.id]
  key_name                    = aws_key_pair.main.key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = 30
  }
  tags = {
    Name = "project-ec2"
  }
  lifecycle {                                         
    ignore_changes = [ami, associate_public_ip_address]
  }
}