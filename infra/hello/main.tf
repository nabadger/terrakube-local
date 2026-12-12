# Test Test Needs no cloud and no mocks. Use it to try out Terrakube workspaces, runs,
# variables and state.

terraform {
  # State lives in Terrakube. Lets you run `terraform state ...` / `terraform plan` locally.
  # Terrakube's own runs replace this with an injected aws_backend_override.tf.
  cloud {
    hostname     = "terrakube-api.localhost"
    organization = "Demo"

    workspaces {
      name = "hello"
    }
  }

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
