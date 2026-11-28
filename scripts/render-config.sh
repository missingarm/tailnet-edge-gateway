#!/usr/bin/env bash
# Render headscale templates from .env into headscale/config/.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ -f .env ]] || { echo "Missing .env. Run: cp .env.example .env" >&2; exit 1; }
command -v envsubst >/dev/null || { echo "Install envsubst: apt install gettext-base" >&2; exit 1; }

set -a; source ./.env; set +a

mkdir -p headscale/config headscale/data headscale/run

# Only substitute the variables we expect, so stray $ signs survive
VARS="\${HEADSCALE_DOMAIN} \${VPS_PUBLIC_IPV4} \${TAILNET_DNS_DOMAIN}"
envsubst "$VARS" < headscale/templates/config.yaml > headscale/config/config.yaml

if [[ ! -f headscale/config/acl.hujson ]]; then
  cp headscale/templates/acl.hujson headscale/config/acl.hujson
  echo "Created headscale/config/acl.hujson. Edit the admin username in it."
fi

echo "Rendered headscale/config/config.yaml for https://${HEADSCALE_DOMAIN}"
