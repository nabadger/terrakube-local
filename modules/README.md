# modules/

Terraform modules for Terrakube's private registry, used by the workspaces in
[`../infra`](../infra/).

| Module | Registry address |
|---|---|
| [`pet-name`](pet-name/) | `terrakube-registry.localhost/Demo/pet-name/random` |

## How versions work

There's one folder per module. A version is a **git tag on this repo** named
`<module>/v<semver>`. Terrakube is registered with tag prefix `pet-name/` and folder
`/modules/pet-name`, so the tag `pet-name/v1.0.0` becomes version `1.0.0`.

```sh
git tag pet-name/v1.0.0
git push origin pet-name/v1.0.0   # so co-workers who clone get it too
```

Terrakube reads tags from your local clone, so a local tag is enough for your own stack.

Terrakube picks up new tags on its refresh schedule. To fetch them sooner, open the module
in the UI's Registry tab.

## Try a release

1. In `pet-name/`, add a `separator` input (`random_pet` supports it) and a `words`
   output (`split(var.separator, random_pet.this.id)`).
2. Commit, then tag `pet-name/v1.1.0`.
3. In `infra/module-test`, the workspace uses `version = "~> 1.0"`, so its next run
   picks up 1.1.0. Pin `version = "1.0.0"` to stay on the old one.
