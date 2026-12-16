
provider "aws" {
  region = var.aws_region
}

# Create a VPC
resource "aws_vpc" "first_vpc" {
  cidr_block = "10.0.0.0/16"
  
  tags = {
    Name = "my_vpc"
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.first_vpc.id

  tags = {
    Name = "my_igw"
  }
}

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.first_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "public_route_table"
  }
}
resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.SUBNET1.id
  route_table_id = aws_route_table.public_rt.id
}


resource "aws_security_group" "allow_tls" {
  name        = "allow_tls"
  description = "Allow all inbound and outbound traffic"
  vpc_id      = aws_vpc.first_vpc.id

  # Allow anyone to ENTER
  ingress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Allow anyone to EXIT
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "allow_tls"
  }
}

resource "aws_subnet" "SUBNET1" {
  vpc_id     = aws_vpc.first_vpc.id
  cidr_block = "10.0.1.0/24"
  availability_zone       = var.aws_region

  tags = {
    Name = "my_subnet"
  }
}
resource "aws_ebs_volume" "hd1" {
  availability_zone = var.aws_region
  size              = 2

  tags = {
    Name = "firstebs"
  }
}

# Generate private and public key
resource "tls_private_key" "my_key" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

# Save private key locally
resource "local_file" "my_private_key" {
  content         = tls_private_key.my_key.private_key_pem
  filename        = "${path.module}/mykey.pem"
  file_permission = "0600"
}

# Upload public key to AWS
resource "aws_key_pair" "my_key_pair" {
  key_name   = "my-terraform-key"
  public_key = tls_private_key.my_key.public_key_openssh
}



resource "aws_instance" "my_EC2_INVPC" {
  ami           = "ami-088eb9d59b000755d"
  instance_type = "t3.micro"
  subnet_id = aws_subnet.SUBNET1.id
  vpc_security_group_ids = [aws_security_group.allow_tls.id]
  key_name = aws_key_pair.my_key_pair.key_name
  associate_public_ip_address = true

  tags = {
    Name = "VPC_EC2"
  }
}

resource "aws_volume_attachment" "ebs_att" {
  device_name = "/dev/sdh"
  volume_id   = aws_ebs_volume.hd1.id
  instance_id = aws_instance.my_EC2_INVPC.id
}

resource "null_resource" "webserver" {

  triggers = {
    instance_id = aws_instance.my_EC2_INVPC.id
  }

  connection {
    type        = "ssh"
    user        = "ec2-user"
    private_key = tls_private_key.my_key.private_key_pem
    host        = aws_instance.my_EC2_INVPC.public_ip
  }

  provisioner "remote-exec" {
    inline = [
      "sudo yum install -y httpd",
      "sudo systemctl start httpd",
      "sudo systemctl enable httpd",
      "echo '<h1>Hello! My First Terraform Web Server</h1>' | sudo tee /var/www/html/index.html",
      "echo '<p>Website deployed using Terraform Provisioner!</p>' | sudo tee -a /var/www/html/index.html"
    ]
  }
}
