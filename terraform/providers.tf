terraform {
  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }

  # For team use, keep state in S3 with locking instead of on your laptop.
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = "asg-lab"
      ManagedBy = "terraform"
    }
  }
}
