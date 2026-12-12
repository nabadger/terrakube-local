# Calls the pet-name module from Terrakube's private registry.
# The registry reads versions from this repo's tags (see modules/README.md)
# (tag "pet-name/v1.0.0" -> version 1.0.0).

terraform {
  # State lives in Terrakube. Lets you run `terraform state ...` / `terraform plan` locally.
  # Terrakube's own runs replace this with an injected aws_backend_override.tf.
  cloud {
    hostname     = "terrakube-api.localhost"
    organization = "Demo"

    workspaces {
      name = "module-test"
    }
  }
}

module "pet" {
  source  = "terrakube-registry.localhost/Demo/pet-name/random"
  version = "~> 1.0"

  prefix = "demo"
}

output "name" {
  value = module.pet.name
}
