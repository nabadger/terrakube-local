# Needs no cloud and no mocks. Use it to try out Terrakube workspaces, runs,
# variables and state.

terraform {
  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

variable "prefix" {
  type    = string
  default = "hello"
}

resource "random_pet" "name" {
  prefix = var.prefix
}

output "name" {
  value = random_pet.name.id
}
