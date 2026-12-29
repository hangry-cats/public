# Droplet reverse proxy

[Caddy](https://caddyserver.com) is the single public entrypoint for the
DigitalOcean droplet. It terminates HTTPS, gets and renews Let's Encrypt
certificates automatically, and routes each subdomain to an app on a local port.

| Subdomain                    | Upstream         |
| ---------------------------- | ---------------- |
| `borpush.hangrycats.online`  | `127.0.0.1:8080` |
| `brofence.hangrycats.online` | `127.0.0.1:8081` |
| `birdgame.hangrycats.online` | `127.0.0.1:8082` |

Plain HTTP is redirected to HTTPS. WebSockets work with no extra config.

## Files

- `Caddyfile`: sites and routing. Add a new app by copying one site block.
- `compose.yaml`: runs Caddy with host networking so it can bind 80/443 and
  reach the apps on `127.0.0.1`.
- `.env.example`: copy to `.env` and set `ACME_EMAIL` (Let's Encrypt notices).

## 1. DNS

Point each subdomain at the droplet's public IP (A record, plus AAAA if the
droplet has IPv6):

```
borpush.hangrycats.online   A   <droplet IPv4>
brofence.hangrycats.online  A   <droplet IPv4>
birdgame.hangrycats.online  A   <droplet IPv4>
```

A wildcard `*.hangrycats.online A <droplet IPv4>` also works. Wait until
`dig +short brofence.hangrycats.online` returns the droplet IP before starting
Caddy, or the first certificate requests will fail (Caddy retries, but Let's
Encrypt rate limits failed attempts).

If DNS is on Cloudflare, use "DNS only" (grey cloud) so Caddy, not Cloudflare,
terminates TLS.

## 2. Firewall

Only SSH, HTTP and HTTPS should be reachable from the internet:

```sh
ufw allow OpenSSH
ufw allow 80/tcp     # ACME HTTP challenge + redirect to HTTPS
ufw allow 443/tcp    # HTTPS
ufw allow 443/udp    # HTTP/3 (optional)
ufw enable
```

Do the same in a DigitalOcean Cloud Firewall if you use one. Do **not** open
8080-8082.

Important: Docker writes its own iptables rules and **bypasses ufw** for
published ports. If an app runs in Docker, publish it on loopback only, so it
is reachable by Caddy but not from the internet:

```yaml
ports:
  - "127.0.0.1:8081:8080"   # not "8081:8080"
```

Apps running directly on the host should listen on `127.0.0.1` for the same
reason.

## 3. Run

```sh
cd proxy
cp .env.example .env    # then edit ACME_EMAIL
docker compose up -d
docker compose logs -f caddy   # watch certificates being issued
```

Certificates are stored in the `caddy_data` volume and renewed automatically
well before expiry. Don't delete that volume, or Caddy will request new
certificates on next start.

## Changing routes

Edit `Caddyfile`, then reload with no downtime:

```sh
docker compose exec -w /etc/caddy caddy caddy reload
```

Validate first with:

```sh
docker compose exec -w /etc/caddy caddy caddy validate
```
