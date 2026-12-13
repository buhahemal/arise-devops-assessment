variable "account_id" {
  description = "Account A ID (where the ci user lives)."
  type        = string
  default     = "000000000000"
  validation {
    condition     = can(regex("^[0-9]{12}$", var.account_id))
    error_message = "account_id must be a 12-digit AWS account ID."
  }
}

variable "region" {
  type    = string
  default = "ap-south-1"
}

variable "ecr_repo" {
  description = "The one ECR repository CI may push to."
  type        = string
  default     = "app"
}

variable "ecs_cluster" {
  type    = string
  default = "prod"
}

variable "ecs_service" {
  description = "The one ECS service CI may deploy."
  type        = string
  default     = "app-svc"
}

variable "artifact_bucket" {
  description = "Build-artifact bucket CI may read (never write)."
  type        = string
  default     = "build-artifacts"
}

variable "task_role_arns" {
  description = "Task and execution role ARNs the new task definition uses; CI may pass only these, and only to ECS tasks."
  type        = list(string)
  default     = ["arn:aws:iam::000000000000:role/app-task-role", "arn:aws:iam::000000000000:role/app-task-execution-role"]
}

variable "aws_profile" {
  type    = string
  default = null
}

variable "offline" {
  type    = bool
  default = false
}
