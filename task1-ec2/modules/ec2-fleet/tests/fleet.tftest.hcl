mock_provider "aws" {}

variables {
  environment = "dev"
  owner       = "hemal"
  ami_id      = "ami-0123456789abcdef0"
  instances = {
    "web-01"    = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "ssh-ed25519 AAAA web" }
    "app-01"    = { instance_type = "t3.small", root_volume_type = "gp3", root_volume_size = 30, public_key = "ssh-ed25519 AAAA app" }
    "cache-01"  = { instance_type = "r5.large", root_volume_type = "gp3", root_volume_size = 50, public_key = "ssh-ed25519 AAAA cache" }
    "worker-01" = { instance_type = "c5.large", root_volume_type = "gp2", root_volume_size = 40, public_key = "ssh-ed25519 AAAA worker" }
    "db-01"     = { instance_type = "m5.large", root_volume_type = "io2", root_volume_size = 100, iops = 3000, protected = true, public_key = "ssh-ed25519 AAAA db" }
  }
}

run "five_instances_with_outputs" {
  command = apply
  assert {
    condition     = length(output.instance_ids) == 5 && length(output.private_ips) == 5
    error_message = "expected 5 ids and 5 private ips"
  }
  assert {
    condition     = alltrue([for k in ["web-01", "app-01", "cache-01", "worker-01", "db-01"] : contains(keys(output.instance_ids), k) && contains(keys(output.private_ips), k)])
    error_message = "outputs must be keyed by instance name"
  }
}

run "tags_present" {
  command = apply
  assert {
    condition     = aws_instance.protected["db-01"].tags["Name"] == "db-01" && aws_instance.protected["db-01"].tags["Owner"] == "hemal" && aws_instance.protected["db-01"].tags["Environment"] == "dev"
    error_message = "Name, Environment and Owner tags required"
  }
  assert {
    condition     = aws_instance.standard["web-01"].tags["Name"] == "web-01" && aws_instance.standard["web-01"].tags["Owner"] == "hemal" && aws_instance.standard["web-01"].tags["Environment"] == "dev"
    error_message = "Name, Environment and Owner tags required on standard instances"
  }
}

run "one_protected_four_standard" {
  command = plan
  assert {
    condition     = length(aws_instance.protected) == 1 && length(aws_instance.standard) == 4
    error_message = "db-01 must be the only protected instance"
  }
}

run "five_distinct_key_pairs" {
  command = plan
  assert {
    condition     = length(aws_key_pair.this) == 5
    error_message = "each instance gets its own key pair"
  }
}

run "io2_volume_used" {
  command = plan
  assert {
    condition     = aws_instance.protected["db-01"].root_block_device[0].volume_type == "io2" && aws_instance.protected["db-01"].root_block_device[0].iops == 3000
    error_message = "db-01 must use io2 with iops"
  }
}

run "rejects_four_instances" {
  command = plan
  variables {
    instances = {
      "web-01"    = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "app-01"    = { instance_type = "t3.small", root_volume_type = "gp3", root_volume_size = 30, public_key = "k" }
      "cache-01"  = { instance_type = "r5.large", root_volume_type = "gp3", root_volume_size = 50, public_key = "k" }
      "worker-01" = { instance_type = "c5.large", root_volume_type = "io2", root_volume_size = 40, iops = 3000, protected = true, public_key = "k" }
    }
  }
  expect_failures = [var.instances]
}

run "rejects_no_io_volume" {
  command = plan
  variables {
    instances = {
      "a" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k", protected = true }
      "b" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "c" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "d" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "e" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
    }
  }
  expect_failures = [var.instances]
}

run "rejects_io2_without_iops" {
  command = plan
  variables {
    instances = {
      "a" = { instance_type = "t3.micro", root_volume_type = "io2", root_volume_size = 20, public_key = "k", protected = true }
      "b" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "c" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "d" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "e" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
    }
  }
  expect_failures = [var.instances]
}

run "rejects_no_protected_instance" {
  command = plan
  variables {
    instances = {
      "a" = { instance_type = "t3.micro", root_volume_type = "io2", root_volume_size = 20, iops = 3000, public_key = "k" }
      "b" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "c" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "d" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
      "e" = { instance_type = "t3.micro", root_volume_type = "gp3", root_volume_size = 20, public_key = "k" }
    }
  }
  expect_failures = [var.instances]
}
