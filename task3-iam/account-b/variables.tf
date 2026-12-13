variable "account_a_id" {
  description = "12-digit ID of Account A (users, groups, roleA, roleB)."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_a_id))
    error_message = "account_a_id must be a 12-digit AWS account ID."
  }
}

variable "account_b_id" {
  description = "12-digit ID of Account B (roleC and the shared bucket)."
  type        = string
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_b_id))
    error_message = "account_b_id must be a 12-digit AWS account ID."
  }
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "aws_profile" {
  description = "Named AWS CLI profile for this account. Never the default profile."
  type        = string
  default     = null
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

variable "bucket_name" {
  description = "Name of the single S3 bucket roleC may use."
  type        = string
}
