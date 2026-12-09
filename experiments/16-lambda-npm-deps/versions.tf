terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "6.57.1"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "2.7.1"
    }
  }
  backend "s3" {
    bucket       = "my-tf-state-3y5"
    key          = "terraform/play/16-lambda-npm-deps.tfstate"
    region       = "ap-south-1"
    use_lockfile = true
  }
}

variable "region" {
  description = "The AWS region where resources will be created"
  default     = "ap-south-1"
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      "managed_by" = "terraform",
      "region"     = var.region,
      "project"    = "tf-play"
    }
  }
}
