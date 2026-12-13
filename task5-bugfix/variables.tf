variable "account_a_id" {
  description = "Account A (where roleB lives)."
  type        = string
  default     = "000000000000"
}

variable "bucket_name" {
  description = "The single bucket roleC may use."
  type        = string
}

variable "offline" {
  description = "Skip credential lookups (offline plan)."
  type        = bool
  default     = false
}
