# Default template: "Plan, approve, apply".
# The job pauses after the plan until a member of TERRAKUBE_ADMIN approves it in the UI.

terraform {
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
