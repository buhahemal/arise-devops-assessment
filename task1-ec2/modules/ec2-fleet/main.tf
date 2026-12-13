data "aws_ssm_parameter" "al2023" {
  count = var.ami_id == null ? 1 : 0
  name  = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  ami_id = var.ami_id != null ? var.ami_id : data.aws_ssm_parameter.al2023[0].value

  protected_instances = { for k, v in var.instances : k => v if v.protected }
  standard_instances  = { for k, v in var.instances : k => v if !v.protected }

  # iops is only valid for io1, io2 and gp3 volumes.
  iops_types = ["io1", "io2", "gp3"]
}

# One key pair per instance, built from public keys only (no private key ever enters state).
resource "aws_key_pair" "this" {
  for_each   = var.instances
  key_name   = "${var.environment}-${each.key}"
  public_key = each.value.public_key
}

# Instances that must survive an accidental `terraform destroy` or a removed map entry.
# lifecycle.prevent_destroy has to be a literal, so protected instances need their own block.
resource "aws_instance" "protected" {
  for_each = local.protected_instances

  ami                     = local.ami_id
  instance_type           = each.value.instance_type
  key_name                = aws_key_pair.this[each.key].key_name
  subnet_id               = var.subnet_id
  disable_api_termination = true
  monitoring              = true
  ebs_optimized           = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = each.value.root_volume_type
    volume_size = each.value.root_volume_size
    iops        = contains(local.iops_types, each.value.root_volume_type) ? each.value.iops : null
    encrypted   = true
  }

  tags = {
    Name        = each.key
    Environment = var.environment
    Owner       = var.owner
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_instance" "standard" {
  for_each = local.standard_instances

  ami           = local.ami_id
  instance_type = each.value.instance_type
  key_name      = aws_key_pair.this[each.key].key_name
  subnet_id     = var.subnet_id
  monitoring    = true
  ebs_optimized = true

  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    volume_type = each.value.root_volume_type
    volume_size = each.value.root_volume_size
    iops        = contains(local.iops_types, each.value.root_volume_type) ? each.value.iops : null
    encrypted   = true
  }

  tags = {
    Name        = each.key
    Environment = var.environment
    Owner       = var.owner
  }
}
