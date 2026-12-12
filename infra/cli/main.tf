# CLI-driven workflow: you run terraform here, the run happens in Terrakube.
# Needs Terraform >= 1.1 on your machine.
#
#   terraform login terrakube-api.localhost   # browser login via Dex
#   terraform init
#   terraform plan     # logs stream back from the Terrakube executor
#   terraform apply

terraform {
  cloud {
    hostname     = "terrakube-api.localhost"
    organization = "Demo"

    workspaces {
      name = "cli-demo"
    }
  }

  required_providers {
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

resource "random_pet" "name" {
  prefix = "cli"
}

# Shows where the run actually happens: the hostname printed in the streamed
# logs is the terrakube-executor container, not your laptop.
resource "terraform_data" "where" {
  triggers_replace = [random_pet.name.id]

  provisioner "local-exec" {
    command = "echo \"running on: $(hostname)\""
  }
}

output "name" {
  value = random_pet.name.id
}
