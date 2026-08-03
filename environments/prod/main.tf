terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
  backend "s3" {
    bucket = "REPLACE_WITH_YOUR_TF_STATE_BUCKET"
    key    = "environments/prod/terraform.tfstate"
    region = "us-east-1"
  }
}

provider "aws" {
  region = "us-east-1"
}

module "vpc" {
  source      = "../../modules/vpc"
  environment = "prod"
  vpc_cidr    = "10.2.0.0/16"
  az_count    = 3
}

module "app" {
  source            = "../../modules/ec2-app"
  environment       = "prod"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  instance_type     = "t3.medium"
  instance_count    = 3
  ami_id            = "ami-REPLACE_WITH_CURRENT_AMAZON_LINUX_2023_AMI"
}

output "app_public_ips" {
  value = module.app.instance_public_ips
}
