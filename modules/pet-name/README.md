# pet-name

Demo module for the local Terrakube registry. Generates a random name such as
`pet-fluent-walrus` with `random_pet`. Creates no infrastructure.

```hcl
module "pet" {
  source  = "terrakube-registry.localhost/Demo/pet-name/random"
  version = "1.0.0"
  prefix  = "demo"
}
```

## Inputs
| Name | Default | Description |
|---|---|---|
| `prefix` | `pet` | Prefix for the name |
| `length` | `2` | Number of words |

## Outputs
| Name | Description |
|---|---|
| `name` | The generated name |
