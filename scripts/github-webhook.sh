#!/usr/bin/env bash
# Lets Terrakube create a GitHub webhook that GitHub can actually reach.
#
# Terrakube creates the hook itself, with the URL https://<TerrakubeHostname>/webhook/...,
# and GitHub refuses terrakube-api.localhost. So this script:
#   1. starts the public tunnel (github profile) and reads its URL,
#   2. restarts terrakube-api with the tunnel host as its hostname,
#   3. waits while you click Save on the workspace's Webhook settings, until a new hook
#      is recorded (dedicated hooks are made during the save, shared ones by a background job),
#   4. restarts terrakube-api with its normal hostname (also on Ctrl-C or error).
# Terrakube never changes a hook's URL later, so it keeps pointing at the tunnel.
# Don't run jobs while it runs: the same hostname is used for state URLs.
set -euo pipefail
cd "$(dirname "$0")/.."

TIMEOUT_MIN=${TIMEOUT_MIN:-10}

db() { docker compose exec -T postgresql psql -U terrakube -d terrakube -At -c "$1"; }
hook_count() {
  db "select (select count(*) from webhook where remote_hook_id is not null and remote_hook_id <> '')
           + (select count(*) from repo_webhook where remote_hook_id is not null and remote_hook_id <> '')"
}
wait_api() {
  for _ in $(seq 1 90); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' https://terrakube-api.localhost/actuator/health)" = 200 ] && return 0
    sleep 2
  done
  echo "terrakube-api did not become healthy; see: docker compose logs terrakube-api" >&2
  return 1
}

restored=0
restore() {
  [ "$restored" = 1 ] && return
  restored=1
  echo "==> Restoring terrakube-api's normal hostname"
  docker compose up -d terrakube-api >/dev/null 2>&1
  wait_api && echo "==> terrakube-api is back on terrakube-api.localhost"
}

echo "==> Starting the tunnel (github profile)"
docker compose --profile github up -d tunnel webhook-proxy >/dev/null 2>&1
url=""
for _ in $(seq 1 30); do
  url=$(docker compose logs tunnel 2>/dev/null | grep -o 'https://[a-z0-9-]*\.trycloudflare\.com' | tail -1 || true)
  [ -n "$url" ] && break
  sleep 2
done
[ -n "$url" ] || { echo "No tunnel URL yet; see: docker compose logs tunnel" >&2; exit 1; }
host=${url#https://}
echo "    tunnel: $url"

before=$(hook_count)

trap restore EXIT
echo "==> Restarting terrakube-api with hostname $host"
TK_API_HOSTNAME="$host" docker compose up -d terrakube-api >/dev/null 2>&1
wait_api

cat <<EOF

    Now, in https://terrakube.localhost: open the GitHub-connected workspace
    -> Settings -> Webhook, set it up (e.g. Pull request event, template "Plan") and click Save.
    Waiting up to ${TIMEOUT_MIN} min for GitHub to confirm a new hook... (Ctrl-C to give up)

EOF
deadline=$(( $(date +%s) + TIMEOUT_MIN * 60 ))
while [ "$(date +%s)" -lt "$deadline" ]; do
  if [ "$(hook_count)" -gt "$before" ]; then
    echo "==> Hook created on GitHub, pointing at $url/webhook/..."
    sleep 3  # let a shared-hook sync job finish its save
    restore
    cat <<EOF

    Done. Open a PR that changes a file under the workspace folder.
    Deliveries: GitHub repo -> Settings -> Webhooks -> the hook -> Recent Deliveries.
    If the tunnel restarts, its URL changes: edit the hook's URL on GitHub to the new one
    (docker compose logs tunnel | grep trycloudflare), keeping the /webhook/... path.
    Stop exposing it: docker compose --profile github stop tunnel webhook-proxy
EOF
    exit 0
  fi
  sleep 3
done
echo "No new hook within ${TIMEOUT_MIN} min. If Save showed an error, check the browser's" >&2
echo "Network tab (the 'operations' response) or: docker compose logs terrakube-api" >&2
exit 1
