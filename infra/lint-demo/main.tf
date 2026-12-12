# Default template: "Lint, plan, apply".
# Before the plan, a bash step runs `terraform fmt -check` and `terraform validate`.
# If either fails, the plan is skipped and the job fails.
#
# To see it fail: commit a badly formatted change here (e.g. misalign the "=" below),
# start a job, then revert the commit.

terraform {
  # State lives in Terrakube. Lets you run `terraform state ...` / `terraform plan` locally.
  # Terrakube's own runs replace this with an injected aws_backend_override.tf.
  cloud {
    hostname     = "terrakube-api.localhost"
    organization = "Demo"

    workspaces {
      name = "lint-demo"
    }
  }

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

variable "length" {
  type    = number
  default = 3
}

resource "random_pet" "name" {
  prefix = "lint"
  length = var.length
}

output "name" {
  value = random_pet.name.id
}
