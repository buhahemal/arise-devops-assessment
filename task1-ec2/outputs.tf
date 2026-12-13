output "instance_ids" {
  description = "Instance name to instance ID."
  value       = module.fleet.instance_ids
}

output "private_ips" {
  description = "Instance name to private IP."
  value       = module.fleet.private_ips
}
