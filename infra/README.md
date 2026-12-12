# infra/

The root Terraform configurations ("entrypoints"). Each folder is one Terrakube workspace
in the **Demo** org.

| Folder | Workspace | How it runs |
|---|---|---|
| [`hello/`](hello/) | `hello` | Terrakube clones this repo. Only `random_pet`: no cloud, no mocks |
| [`aws-mock/`](aws-mock/) | `aws-mock` | Terrakube clones this repo. Real AWS provider against the Moto mock (`http://aws-mock:5000`) |
| [`module-test/`](module-test/) | `module-test` | Terrakube clones this repo. Calls `pet-name` from the private registry ([`../modules`](../modules/)) |
| [`approval-demo/`](approval-demo/) | `approval-demo` | Terrakube clones this repo. Template **Plan, approve, apply**: waits for admin approval |
| [`lint-demo/`](lint-demo/) | `lint-demo` | Terrakube clones this repo. Template **Lint, plan, apply**: `fmt -check` + `validate` first |
| [`cli/`](cli/) | `cli-demo` | **You** run `terraform` locally. The run happens in Terrakube |

The git-connected workspaces run what's **committed** on the demo branch (`main` by default,
`TK_DEMO_BRANCH` in `.env`). Commit before starting a run.

Every folder has a `cloud` block pointing at its Demo workspace, so you can inspect Terrakube's
state from any of them (Terraform ≥ 1.1, after `terraform login terrakube-api.localhost`):

```sh
cd infra/approval-demo
terraform init
terraform state list
terraform output
```

When Terrakube itself runs a workspace, the executor injects `aws_backend_override.tf`, which
replaces the `cloud` block. So the block only matters for local commands.

> This is a demo, so there's a shortcut: `terraform apply` from your laptop also works on the
> git-connected workspaces. It applies **your local, possibly uncommitted** files through Terrakube's
> CLI template, where typing `yes` counts as the approval. That skips git, and skips
> `approval-demo`'s admin approval. Prefer starting runs from the UI.

## CLI-driven run (`cli/`)

Needs Terraform ≥ 1.1 on your machine, with the stack running and the mkcert CA trusted.

```sh
cd infra/cli
terraform login terrakube-api.localhost   # opens the browser: admin@example.com / admin
terraform init
terraform plan
terraform apply                           # type "yes" to approve the run in Terrakube
```

`terraform login` stores a short-lived token in `~/.terraform.d/credentials.tfrc.json`,
outside this repo. Run it again when the token expires. Uncommitted changes in `cli/` are
fine: the CLI uploads your local files.

All workspaces run inside Terrakube's executor. That's why they can reach Docker service
names such as `aws-mock`.
