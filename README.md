# terrakube-local

A local Terrakube sandbox you can run on a laptop with no cloud account. It includes:

- **Terrakube** (UI, API, executor, registry) with Dex/LDAP for login
- **MinIO**, where Terrakube stores Terraform state, logs and outputs. You don't configure a separate remote backend: Terrakube *is* the backend.
- **Moto**, a mock AWS API, so workspaces can create S3 buckets, SQS queues, DynamoDB tables and so on
- A **Demo** org, created by a one-shot `seed` container, in place of the upstream sample orgs
- Optional: a **GitHub webhook tunnel**, so pull requests trigger Terrakube plans

## Layout

| Folder | What's in it |
|---|---|
| `docker-compose.yml`, `config/`, `scripts/` | The Terrakube stack and the seed |
| [`infra/`](infra/) | Root configs. One folder per Demo workspace: `hello`, `aws-mock`, `module-test`, `cli` |
| [`modules/`](modules/) | Modules for the private registry (`pet-name`). Versions are git tags such as `pet-name/v1.0.0` |

Terrakube needs a git URL, not a folder. The `git-server` container serves **this repo's own `.git`**, read-only, at `git://git-server/terrakube-local.git` on the internal Docker network. Workspaces run what's committed on `main`, and module versions are this repo's tags. There's no GitHub dependency: clone, start, done.

Runs Terrakube **2.34.3** (`TK_VERSION` in `.env`). The compose setup is based on upstream's [`docker-compose`](https://github.com/terrakube-io/terrakube/tree/main/docker-compose).

## Safe to publish

| What | Where | Committed? |
|---|---|---|
| Service passwords and signing secrets | `.env`, random values made by `scripts/setup.sh` | No (git-ignored) |
| TLS cert, key and local CA | `certs/`, made by mkcert | No (git-ignored) |
| GitHub OAuth app / GitHub App credentials | Entered in the Terrakube UI and stored in the local Postgres volume | No |
| Demo login users (`admin@example.com` / `admin`, `dev@example.com` / `dev`, …) | `config/ldap/users.ldif` | Yes. These are well-known upstream demo values and only reachable on `127.0.0.1` |
| AWS keys in `infra/aws-mock` | Dummy `mock`/`mock` | Yes. Moto accepts anything |
| `terraform login` token | `~/.terraform.d/credentials.tfrc.json` on your machine | No (outside all repos) |

All published ports bind to `127.0.0.1`. The GitHub tunnel (optional) forwards only `POST /webhook/v{1,2}/<id>`. Everything else gets a 404.

The `checks` GitHub Action runs gitleaks and `terraform fmt` on every PR.

## Quick start

Requirements: Docker with Compose, and [mkcert](https://github.com/FiloSottile/mkcert).

```sh
git clone https://github.com/nabadger/terrakube-local.git && cd terrakube-local
./scripts/setup.sh      # creates .env + certs/ (once)
docker compose up -d
docker compose wait seed   # returns once the Demo org exists (~1-2 min)
```

> Opened the UI before the seed finished, or after a `down -v`, and see **no organizations**? Reload the page. If that doesn't help, log out and back in: the old browser session belongs to the previous stack.

Open <https://terrakube.localhost> and log in as `admin@example.com` / `admin`, then open the **Demo** org.

The Demo org has workspaces `hello`, `aws-mock`, `module-test`, `approval-demo`, `lint-demo` and `cli-demo`, all tagged `team = demo-team` (use the tag filter on the workspace list), plus the `pet-name` module in the Registry tab.

Two teams, matching LDAP groups:

| Login | Team | Can |
|---|---|---|
| `admin@example.com` / `admin` | `TERRAKUBE_ADMIN` | Everything, including approving |
| `dev@example.com` / `dev` | `demo-team` | Start jobs (plan). Can't approve or destroy, so on `approval-demo` an apply always waits for an admin |

Teams, tags and workspaces are defined in `TEAMS`, `WORKSPACE_TAGS` and `WORKSPACES` in `scripts/seed.py`. Users and groups are in `config/ldap/users.ldif`.

> **First time only (repo owner):** the demo needs at least one commit on `main` and the tag `pet-name/v1.0.0`:
> ```sh
> git init -b main && git add -A && git commit -m "Terrakube local demo"
> git tag pet-name/v1.0.0
> docker compose run --rm seed   # if the stack was already running before the first commit
> ```
> Anyone who clones the repo gets the commit and the tag automatically.

Useful local endpoints:
- MinIO console: <http://127.0.0.1:9001>. User `terrakube`, password `TK_MINIO_SECRET_KEY` from `.env`. This is where state files go.
- Mock AWS: `http://127.0.0.1:5000`, e.g. `AWS_ACCESS_KEY_ID=x AWS_SECRET_ACCESS_KEY=x aws --endpoint-url http://127.0.0.1:5000 s3 ls`

> Ports 80 and 443 on 127.0.0.1 must be free. If `10.213.0.0/24` clashes with your VPN, change the `TK_SUBNET*` and `TK_TRAEFIK_IP` values in `.env`.

## Try it

1. **No mocks.** In the Demo org, open `hello` and start a job with *Plan and apply*.
2. **Mock AWS.** Do the same for `aws-mock`. After apply, check the result:
   `aws --endpoint-url http://127.0.0.1:5000 s3 ls` (any dummy creds).
3. **Private registry.** The **Registry** tab shows `pet-name` and its versions. Run `module-test`, and its `terraform init` downloads the module from `terrakube-registry.localhost`. To see version constraints at work, follow "Try a release" in [`modules/`](modules/).
4. **Approval gate.** Start a job on `approval-demo` with the template **Plan, approve, apply**. After the plan it waits for a `TERRAKUBE_ADMIN` member to approve it on the job page. Then it applies. The workspace also has *require approval to apply* switched on: users without the approve right can't start it with a template that skips approval. Admins still can.
5. **Lint first.** Start a job on `lint-demo` with **Lint, plan, apply**. A bash step runs `terraform fmt -check` and `terraform validate` before the plan. To see it fail, commit a badly formatted change to `infra/lint-demo/main.tf`, run again, then revert the commit.
6. **Local CLI run.** In `infra/cli`, run `terraform login terrakube-api.localhost`, then `terraform init/plan/apply`. You need Terraform ≥ 1.1. The run shows up under `cli-demo`.

Workspaces run inside the executor container, so they use Docker service names such as `http://aws-mock:5000`, not `localhost`. Git-connected workspaces only see **committed** changes. To add workspaces or modules, edit `WORKSPACES` / `MODULES` in `scripts/seed.py` and run `docker compose run --rm seed`.

## Pull requests from GitHub (optional)

Terrakube registers a webhook on your repo pointing at `https://terrakube-api.localhost/webhook/...`. GitHub can't reach that address. The `github` profile adds a public tunnel (a Cloudflare quick tunnel, no account needed) in front of a proxy that only lets webhook calls through.

1. **Create a VCS connection** in Terrakube: *Organization settings → VCS Providers → GitHub*. Use a GitHub OAuth App or GitHub App on your personal account. Its client ID/secret go into the Terrakube UI only. Give it the narrowest repo access you can (e.g. a GitHub App installed on just this repo).
2. **Create a workspace** using that connection, pointing at this repo on GitHub and a folder (e.g. `/infra/aws-mock`). In the workspace *Webhook* settings, enable pull request events. Terrakube then creates the webhook on GitHub.
3. **Start the tunnel and get its URL:**
   ```sh
   docker compose --profile github up -d
   docker compose logs tunnel | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com'
   ```
4. **Repoint the webhook.** In GitHub: *repo → Settings → Webhooks → the Terrakube hook → Edit*. Replace `https://terrakube-api.localhost` with the tunnel URL and keep the rest of the path. Leave the secret alone. Terrakube only updates the event list later, never the URL, so this edit sticks.
5. Open a PR that changes a file under the workspace folder. Use *Recent Deliveries → Redeliver* in GitHub to retry anything that failed earlier.

Quick tunnel URLs change each time the `tunnel` container restarts, so you'll need to repeat step 4 then. For a fixed URL, use a named Cloudflare tunnel, or `smee.io`/ngrok.

Stop exposing it: `docker compose --profile github stop tunnel webhook-proxy`.

## Terraform CLI login

`terraform login terrakube-api.localhost` works out of the box. Terrakube advertises a login flow that goes through Dex, and Dex already allows Terraform's `localhost:10000/10001` callback. The token is a Dex ID token, so it expires (24h by default). Run `terraform login` again when it does. Every folder under [`infra/`](infra/) has a `cloud` block for its workspace, so `terraform state list` / `terraform output` work in any of them. `infra/cli` is the one meant for CLI-driven runs.

## Reset

```sh
docker compose --profile github down -v --remove-orphans   # -v wipes state, DB and mock data
docker compose up -d                                         # fresh start; the seed re-creates the Demo org
```
