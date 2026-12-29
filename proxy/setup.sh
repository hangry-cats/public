#!/usr/bin/env bash
# One-time setup (and safe to re-run) for the droplet's front proxy.
# Run on a fresh Ubuntu 22.04/24.04 droplet as root, from this folder:
#   sudo bash setup.sh
# Installs Caddy from its official apt repo, installs ./Caddyfile as /etc/caddy/Caddyfile,
# and opens SSH/HTTP/HTTPS in ufw. Caddy then gets and renews Let's Encrypt certificates
# for every site in the Caddyfile on its own (DNS must already point at this droplet).
set -euo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"

if [[ $EUID -ne 0 ]]; then echo "Run as root (or with sudo)." >&2; exit 1; fi

echo "==> Packages"
apt-get update -y
apt-get install -y ca-certificates curl gnupg debian-keyring debian-archive-keyring apt-transport-https ufw

if ! command -v caddy >/dev/null; then
  echo "==> Caddy"
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | gpg --dearmor --yes -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
  curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' > /etc/apt/sources.list.d/caddy-stable.list
  apt-get update -y
  apt-get install -y caddy
fi

echo "==> Caddyfile"
caddy validate --adapter caddyfile --config "$HERE/Caddyfile" >/dev/null
STAMP="$(date +%Y%m%d-%H%M%S)"
if [[ -f /etc/caddy/Caddyfile ]] && ! cmp -s "$HERE/Caddyfile" /etc/caddy/Caddyfile; then
  cp /etc/caddy/Caddyfile "/etc/caddy/Caddyfile.bak-$STAMP"
  echo "    previous Caddyfile saved as /etc/caddy/Caddyfile.bak-$STAMP"
fi
# Per-app snippets from the old setup (apps used to configure Caddy themselves).
if [[ -d /etc/caddy/Caddyfile.d ]]; then
  mv /etc/caddy/Caddyfile.d "/etc/caddy/Caddyfile.d.bak-$STAMP"
  echo "    old per-app snippets moved to /etc/caddy/Caddyfile.d.bak-$STAMP"
fi
install -m 644 "$HERE/Caddyfile" /etc/caddy/Caddyfile
systemctl enable caddy >/dev/null
systemctl reload caddy || systemctl restart caddy

echo "==> Firewall"
ufw allow OpenSSH >/dev/null
ufw allow 80/tcp >/dev/null
ufw allow 443/tcp >/dev/null
ufw allow 443/udp >/dev/null # HTTP/3
ufw --force enable >/dev/null

echo
echo "Done. Watch certificates being issued with: journalctl -u caddy -f"
