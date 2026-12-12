# CLAUDE.md

Local Terrakube sandbox (docker compose). See README.md for usage; this file is the non-obvious stuff.

## Terrakube version
- Images are pinned to `TK_VERSION=2.34.3` (latest stable at the time; avoid `-beta` tags). When checking
  API fields, env vars or behaviour, read **that tag** of github.com/terrakube-io/terrakube (formerly
  AzBuilder/terrakube), not `main`. Note upstream's own `docker-compose/.env` lags far behind releases.
- Upgrading: diff the seed-relevant models (`rs/team/Team.java`, `rs/workspace/Workspace.java`, ...)
  and `*/src/main/resources/application.properties` env vars between the old and new tags, then
  `docker compose down -v && up -d` (the seed never updates existing items).
- New organizations get default templates automatically: `Plan`, `Plan and apply` (lowercase "a"),
  `Destroy`, `Terraform-Plan/Apply-Cli`, `Terraform-Plan/Destroy-Cli`. CLI runs look these up by name.
  The seed must not recreate those; extra templates go in `CUSTOM_TEMPLATES` in `scripts/seed.py`.
- Template bash steps (executor): order is `beforeInit` scripts -> `terraform init` -> `before`
  scripts -> plan/apply (skipped if a `before` script fails) -> `after` scripts. Scripts run in the
  workspace folder with the job's terraform on PATH. The executor writes `aws_backend_override.tf`
  there, so exclude it from `terraform fmt -check`.
- A workspace's default template only preselects. `requireApproveToApply` (set on `approval-demo`)
  refuses templates that apply without an approval step, but only for users **without** the approve
  right (team `approveJob`); approvers can still pick any template.
- Template steps can publish HTML to the job page's "Structured" tab by writing
  `terrakubeUI.<stepNumber>` into the job context (`$terrakubeApi/context/v1/$jobId`, auth
  `$terrakubeToken`); 2.34.x also renders built-in structured plan/apply output.
- CLI-driven workspaces are `source: empty`, `branch: remote-content`.
- JSON:API type names are the JPA entity names, which can differ from the URL path: e.g. POST to
  `.../workspace/{id}/workspaceTag` with `"type": "workspacetag"` (lowercase).

## Where workspace and module code comes from
- `git-server` serves this repo's own `.git` read-only at `git://git-server/terrakube-local.git`
  (internal network only). Workspaces (`infra/*`) run what's **committed** on `TK_DEMO_BRANCH` (main).
  Uncommitted changes are invisible to them; only `infra/cli` (local `terraform` runs) uploads local files.
- Every `infra/*` folder has a `cloud` block (org `Demo`, workspace = folder's workspace) so local
  `terraform state`/`plan` hit Terrakube. Terrakube's runs ignore it: the injected
  `aws_backend_override.tf` backend replaces `cloud` (verified with terraform 1.9.8). Side effect,
  accepted for the demo: CLI `terraform apply` works on git-connected workspaces too (no VCS
  connection, so `allowRemoteApply` doesn't apply) and bypasses approval templates.
- Module versions are git tags `<module>/vX.Y.Z` (tag prefix `pet-name/`, folder `/modules/pet-name`).
- `scripts/seed.py` (run by the `seed` service) is find-or-create by name: safe to re-run with
  `docker compose run --rm seed`. Add workspaces/modules/teams/tags via its `WORKSPACES`, `MODULES`,
  `TEAMS`, `WORKSPACE_TAGS`. A team name must equal an LDAP group in `config/ldap/users.ldif`
  (after editing it: `docker compose up -d --force-recreate ldap`; LDAP has no volume).
- Tags are key/value on 2.34.x: an org tag is the key, the workspace binding (`workspacetag`) holds `value`.

## Gotchas
- `tf-releases` mirrors HashiCorp's terraform `index.json` because the 2.28.0 executor's Java client got
  HTTP 406 from releases.hashicorp.com (job then hung on "running"). 2.34.3 ships a newer downloader
  library and may not need it; the mirror is kept as a harmless safeguard.
- Jobs run inside the `terrakube-executor` container: Terraform code must use Docker service names
  (`http://aws-mock:5000`), not `localhost`.
- Containers resolve `*.localhost` to their own loopback, so the public names are mapped via
  `extra_hosts` to Traefik's fixed IP (`TK_TRAEFIK_IP`, kept outside `TK_SUBNET_DYNAMIC_RANGE`).
- Dex reaches LDAP at `ldap:389`; service names in config files must match compose service names.
- GitHub webhooks: Terrakube creates the hook itself as `https://<TerrakubeHostname>/webhook/...` and
  GitHub rejects `terrakube-api.localhost`. `scripts/github-webhook.sh` runs the API with
  `TK_API_HOSTNAME=<tunnel host>` only until a hook is recorded (`webhook.remote_hook_id` or
  `repo_webhook.remote_hook_id`), then restores it. Terrakube later PATCHes only a hook's events, never
  its URL. The UI shows "needs Webhooks: write" for **any** HTTP 424 from webhook save; the API maps
  every failure to 424, and the real message is only in the response body (not logged).
- PR webhook events match the event's Branch regex(es) against the PR's **head** branch (use `.*`);
  `config/webhook-proxy.conf` re-resolves `terrakube-api` via Docker DNS (a static proxy_pass kept a stale
  IP after the API was recreated -> 502). GitHub feedback is a commit status (Statuses API), not a check run.

## Safety
- Never commit `.env` or `certs/` (git-ignored). Secrets come only from `.env`, generated by `scripts/setup.sh`.
- Published ports stay bound to `127.0.0.1`. The optional `github` profile tunnel must only forward
  `POST /webhook/...` (see `config/webhook-proxy.conf`).
- Demo LDAP users and the Moto `mock` keys are intentionally public demo values.

## Checking changes
Prefer cheap checks over running plans: `docker compose config -q`, `docker compose run --rm seed`,
`docker run --rm --network terrakube-local_terrakube alpine/git ls-remote git://git-server/terrakube-local.git`,
service logs (`docker compose logs <service>`). Ask before running real plans/applies.
