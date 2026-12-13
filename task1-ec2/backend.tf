# Remote state with DynamoDB locking. Values come from a backend config file so the same
# code works on real AWS and on a local emulator:
#   terraform init -backend-config=backend.hcl
# See backend.hcl.example. The bucket and table are created by ../task2-backend/bootstrap.
terraform {
  backend "s3" {}
}
