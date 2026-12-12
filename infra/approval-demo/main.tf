# Default template: "Plan, approve, apply".
# The job pauses after the plan until a member of TERRAKUBE_ADMIN approves it in the UI.

terraform {
  # State lives in Terrakube. Lets you run `terraform state ...` / `terraform plan` locally.
  # Terrakube's own runs replace this with an injected aws_backend_override.tf.
  cloud {
    hostname     = "terrakube-api.localhost"
    organization = "Demo"

    workspaces {
      name = "approval-demo"
    }
  }

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

variable "environment" {
  type    = string
  default = "prod"
}

resource "random_pet" "release" {
  prefix = var.environment
}

output "release_name" {
  value = random_pet.release.id
}
