variable "state_bucket_name" {
  description = "Globally unique S3 bucket name for Terraform state."
  type        = string
}

variable "lock_table_name" {
  description = "DynamoDB table name used for state locking."
  type        = string
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "aws_profile" {
  type    = string
  default = null
}

variable "allowed_account_ids" {
  type    = list(string)
  default = null
}

variable "aws_endpoint" {
  description = "Local emulator URL. Null means real AWS."
  type        = string
  default     = null
}

variable "offline" {
  type    = bool
  default = false
}
