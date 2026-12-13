provider "aws" {
  region                      = var.region
  profile                     = var.aws_profile
  allowed_account_ids         = var.allowed_account_ids
  skip_credentials_validation = var.offline
  skip_requesting_account_id  = var.offline
  skip_metadata_api_check     = var.offline
  s3_use_path_style           = var.aws_endpoint != null

  endpoints {
    ec2 = var.aws_endpoint
    sts = var.aws_endpoint
    ssm = var.aws_endpoint
    s3  = var.aws_endpoint
  }
}

module "fleet" {
  source = "./modules/ec2-fleet"

  instances   = var.instances
  environment = var.environment
  owner       = var.owner
  ami_id      = var.ami_id
}
