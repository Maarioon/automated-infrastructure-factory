terraform {
  required_providers {
    aws = { source = "hashicorp/aws", version = "~> 5.0" }
  }
  backend "s3" {
    bucket = "REPLACE_WITH_YOUR_TF_STATE_BUCKET"
    key    = "environments/dev/terraform.tfstate"
    region = "us-east-1"
  }
}

provider "aws" {
  region = "us-east-1"
}

module "vpc" {
  source      = "../../modules/vpc"
  environment = "dev"
  vpc_cidr    = "10.0.0.0/16"
  az_count    = 2
}

module "app" {
  source            = "../../modules/ec2-app"
  environment       = "dev"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
  instance_type     = "t3.micro"   # smallest/cheapest tier for dev
  instance_count    = 1
  ami_id            = "ami-REPLACE_WITH_CURRENT_AMAZON_LINUX_2023_AMI"
}

output "app_public_ips" {
  value = module.app.instance_public_ips
}
