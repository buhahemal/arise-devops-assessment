variable "instances" {
  description = "Single input that drives all 5 instances (see modules/ec2-fleet)."
  type = map(object({
    instance_type    = string
    root_volume_type = string
    root_volume_size = number
    public_key       = string
    iops             = optional(number)
    protected        = optional(bool, false)
  }))
}

variable "environment" {
  type = string
}

variable "owner" {
  type = string
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "aws_profile" {
  description = "Named AWS CLI profile. Never use the default profile for this assessment."
  type        = string
  default     = null
}

variable "allowed_account_ids" {
  description = "Safety guard: Terraform refuses to run against any other account."
  type        = list(string)
  default     = null
}

variable "ami_id" {
  description = "Override the AMI. Offline plans and the emulator pass a fixed value."
  type        = string
  default     = null
}

variable "aws_endpoint" {
  description = "Local emulator URL (e.g. http://localhost:4566). Null means real AWS."
  type        = string
  default     = null
}

variable "offline" {
  description = "Skip credential, account-ID and metadata lookups (offline plan or emulator)."
  type        = bool
  default     = false
}
