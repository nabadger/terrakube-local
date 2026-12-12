# Calls the pet-name module from Terrakube's private registry.
# The registry reads versions from this repo's tags (see modules/README.md)
# (tag "pet-name/v1.0.0" -> version 1.0.0).

module "pet" {
  source  = "terrakube-registry.localhost/Demo/pet-name/random"
  version = "~> 1.0"

  prefix = "demo"
}

output "name" {
  value = module.pet.name
}
