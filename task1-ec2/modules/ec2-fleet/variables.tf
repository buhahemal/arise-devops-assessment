variable "instances" {
  description = "Map of instance name to its settings. This single variable drives every instance, key pair and tag."
  type = map(object({
    instance_type    = string
    root_volume_type = string
    root_volume_size = number
    public_key       = string
    iops             = optional(number)
    protected        = optional(bool, false)
  }))

  validation {
    condition     = length(var.instances) == 5
    error_message = "Exactly 5 instances are required."
  }
  validation {
    condition     = anytrue([for v in values(var.instances) : contains(["io1", "io2"], v.root_volume_type)])
    error_message = "At least one instance must use an io1 or io2 root volume."
  }
  validation {
    condition     = alltrue([for v in values(var.instances) : !contains(["io1", "io2"], v.root_volume_type) || v.iops != null])
    error_message = "iops must be set for every io1/io2 root volume."
  }
  validation {
    condition     = anytrue([for v in values(var.instances) : v.protected])
    error_message = "At least one instance must be marked protected = true."
  }
}

variable "environment" {
  description = "Value of the Environment tag."
  type        = string
}

variable "owner" {
  description = "Value of the Owner tag."
  type        = string
}

variable "ami_id" {
  description = "AMI to launch. Null looks up the latest Amazon Linux 2023 AMI from the public SSM parameter."
  type        = string
  default     = null
}

variable "subnet_id" {
  description = "Subnet to launch into. Null uses the default VPC."
  type        = string
  default     = null
}
