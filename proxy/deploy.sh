#!/usr/bin/env bash
# Push proxy/Caddyfile to the droplet and reload Caddy (no downtime). The new file is validated
# on the droplet first; if it is invalid, the running config is left untouched.
#   DROPLET=root@203.0.113.10 bash proxy/deploy.sh
# Optional: SSH_OPTS="-i ~/.ssh/do_key". Needs Caddy already installed there (proxy/setup.sh).
set -euo pipefail
: "${DROPLET:?Set DROPLET=user@host (the droplet you ran proxy/setup.sh on)}"
SSH_OPTS="${SSH_OPTS:-}"
cd "$(dirname "$0")"

echo "==> Upload Caddyfile to $DROPLET"
# shellcheck disable=SC2086
scp $SSH_OPTS -q Caddyfile "$DROPLET:/etc/caddy/Caddyfile.new"

echo "==> Validate and reload"
# shellcheck disable=SC2086
ssh $SSH_OPTS "$DROPLET" 'set -e
  caddy validate --adapter caddyfile --config /etc/caddy/Caddyfile.new >/dev/null
  if ! cmp -s /etc/caddy/Caddyfile.new /etc/caddy/Caddyfile; then cp /etc/caddy/Caddyfile /etc/caddy/Caddyfile.prev 2>/dev/null || true; fi
  chmod 644 /etc/caddy/Caddyfile.new && mv /etc/caddy/Caddyfile.new /etc/caddy/Caddyfile
  systemctl reload caddy
  systemctl --no-pager --lines=5 status caddy'
echo "Deployed."
