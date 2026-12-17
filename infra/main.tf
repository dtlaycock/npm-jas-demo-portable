# Intentionally misconfigured Terraform for JAS IaC Security demos.
# Do not apply — for scanning only.

terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

resource "aws_s3_bucket" "demo_logs" {
  bucket = "jas-npm-demo-logs"
}

resource "aws_s3_bucket_acl" "demo_logs_acl" {
  bucket = aws_s3_bucket.demo_logs.id
  acl    = "public-read"
}

resource "aws_security_group" "demo_web" {
  name        = "jas-demo-web"
  description = "Demo web tier — intentionally open ingress"
  vpc_id      = "vpc-placeholder"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_db_instance" "demo_db" {
  identifier           = "jas-demo-db"
  engine               = "postgres"
  instance_class       = "db.t3.micro"
  allocated_storage    = 20
  username             = "admin"
  password             = "HardcodedDbPassword123!"
  publicly_accessible  = true
  skip_final_snapshot  = true
}
