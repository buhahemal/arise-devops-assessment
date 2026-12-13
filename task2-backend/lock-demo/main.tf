# Tiny root used only to demonstrate remote state + DynamoDB locking on an emulator.
# It needs no AWS resources, so it proves the backend independently of EC2.
terraform {
  required_version = ">= 1.10"
  backend "s3" {}
}

variable "note" {
  type    = string
  default = "first"
}

resource "terraform_data" "demo" {
  input = var.note
}

output "note" {
  value = terraform_data.demo.output
}
