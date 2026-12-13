# Sample fleet. Public keys only; the private halves were discarded after generation.
environment = "dev"
owner       = "hemal"

instances = {
  "web-01" = {
    instance_type    = "t3.micro"
    root_volume_type = "gp3"
    root_volume_size = 20
    public_key       = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEjmcGG1XcMClRky1MNzutsB6v+mTFE6HAcNzG/mTLP7 web-01"
  }
  "app-01" = {
    instance_type    = "t3.small"
    root_volume_type = "gp2"
    root_volume_size = 30
    public_key       = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIDzXQhzlB3B41yN6oThW25x4By75pcmlna/U7R8l6LEN app-01"
  }
  "cache-01" = {
    instance_type    = "r5.large"
    root_volume_type = "io1"
    root_volume_size = 50
    iops             = 2000
    public_key       = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGKZoSScwMhlE9EHfRiQ+4cYRAxlvXfNCI957Ga7p05O cache-01"
  }
  "worker-01" = {
    instance_type    = "c5.large"
    root_volume_type = "standard"
    root_volume_size = 40
    public_key       = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFUx2V5juoUkbh6m+TnkNsQ6OvyHmxPhcpe1J1mfSY19 worker-01"
  }
  "db-01" = {
    instance_type    = "m5.large"
    root_volume_type = "io2"
    root_volume_size = 100
    iops             = 3000
    protected        = true # stateful database host: guarded by prevent_destroy
    public_key       = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHb8JSrH0GlnT8T6+/4ZTjPoASOJksqS6idXWeMQpVCV db-01"
  }
}
