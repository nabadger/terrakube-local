#!/usr/bin/env bash
# One-time local setup: creates .env with random secrets and local TLS certs.
# Both outputs are git-ignored. Safe to re-run: existing files are kept.
set -euo pipefail

cd "$(dirname "$0")/.."

rand_alnum() { LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c "$1"; }
rand_b64_32() { printf '%s' "$(rand_alnum 32)" | base64 | tr -d '\n'; }

# --- .env -------------------------------------------------------------------
if [[ -f .env ]]; then
  echo ".env already exists, leaving it alone."
else
  sed \
    -e "s|^TK_PAT_SECRET=.*|TK_PAT_SECRET=$(rand_b64_32)|" \
    -e "s|^TK_INTERNAL_SECRET=.*|TK_INTERNAL_SECRET=$(rand_b64_32)|" \
    -e "s|^TK_POSTGRES_PASSWORD=.*|TK_POSTGRES_PASSWORD=$(rand_alnum 32)|" \
    -e "s|^TK_REDIS_PASSWORD=.*|TK_REDIS_PASSWORD=$(rand_alnum 32)|" \
    -e "s|^TK_MINIO_SECRET_KEY=.*|TK_MINIO_SECRET_KEY=$(rand_alnum 32)|" \
    .env.example > .env
  chmod 600 .env
  echo "Created .env with random secrets."
fi

# --- TLS certificates ---------------------------------------------------------
if ! command -v mkcert >/dev/null 2>&1; then
  echo "mkcert is not installed. Install it (e.g. 'sudo apt install mkcert' or" >&2
  echo "https://github.com/FiloSottile/mkcert), then run this script again." >&2
  exit 1
fi

mkdir -p certs
if [[ -f certs/fullchain.pem && -f certs/privkey.pem && -f certs/rootCA.pem ]]; then
  echo "certs/ already populated, leaving it alone."
else
  # Adds mkcert's local CA to your system/browser trust stores (may ask for sudo).
  mkcert -install
  mkcert -key-file certs/privkey.pem -cert-file certs/fullchain.pem \
    localhost terrakube.localhost terrakube-api.localhost \
    terrakube-registry.localhost terrakube-executor.localhost \
    terrakube-dex.localhost
  cp "$(mkcert -CAROOT)/rootCA.pem" certs/rootCA.pem
  echo "Created certs/. Restart your browser so it picks up the local CA."
fi

echo
echo "Next: docker compose up -d   then open https://terrakube.localhost"
