# Real AWS provider, pointed at the Moto mock in docker-compose.yml.
# The keys below are DUMMY values. Moto accepts anything. No AWS account is used.

terraform {
  # State lives in Terrakube. Lets you run `terraform state ...` / `terraform plan` locally.
  # Terrakube's own runs replace this with an injected aws_backend_override.tf.
  cloud {
    hostname     = "terrakube-api.localhost"
    organization = "Demo"

    workspaces {
      name = "aws-mock"
    }
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "aws_endpoint" {
  description = "Mock AWS endpoint, as reached from the Terrakube executor container."
  type        = string
  default     = "http://aws-mock:5000"
}

provider "aws" {
  region                      = "us-east-1"
  access_key                  = "mock"
  secret_key                  = "mock"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
  s3_use_path_style           = true

  endpoints {
    s3       = var.aws_endpoint
    sqs      = var.aws_endpoint
    dynamodb = var.aws_endpoint
    iam      = var.aws_endpoint
    sts      = var.aws_endpoint
  }
}

resource "aws_s3_bucket" "demo" {
  bucket = "terrakube-demo"
}

resource "aws_s3_bucket_versioning" "demo" {
  bucket = aws_s3_bucket.demo.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_sqs_queue" "demo" {
  name = "terrakube-demo"
}

resource "aws_dynamodb_table" "demo" {
  name         = "terrakube-demo"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }
}

output "bucket" {
  value = aws_s3_bucket.demo.bucket
}

output "queue_url" {
  value = aws_sqs_queue.demo.url
}
