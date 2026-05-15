terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # ── Remote state (optional — uncomment for team usage) ──────────────
  # backend "s3" {
  #   bucket = "your-terraform-state-bucket"
  #   key    = "devops-e2e/terraform.tfstate"
  #   region = "us-east-1"
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "devops-e2e"
      ManagedBy   = "terraform"
      Environment = "production"
    }
  }
}
