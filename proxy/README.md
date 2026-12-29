# Droplet reverse proxy

[Caddy](https://caddyserver.com), installed natively from its apt repo and run by
systemd, is the single public entrypoint for the DigitalOcean droplet. It
terminates HTTPS, gets and renews Let's Encrypt certificates automatically, and
routes each subdomain to an app listening on a local port.

| Subdomain                    | Upstream         | App repo                 |
| ---------------------------- | ---------------- | ------------------------ |
| `borpush.hangrycats.online`  | `127.0.0.1:8080` | `hangry-cats/bropush`    |
| `brofence.hangrycats.online` | `127.0.0.1:8081` | `hangry-cats/brofence`   |
| `birdgame.hangrycats.online` | `127.0.0.1:8082` | `hangry-cats/birdgame` (client) |
| `birdgame-api.hangrycats.online` | `127.0.0.1:8083` | `hangry-cats/birdgame` (multiplayer WebSocket API) |

Plain HTTP is redirected to HTTPS. WebSockets work with no extra config.

The apps no longer install or configure Caddy and never touch ports 80/443.
Each one runs as its own systemd service bound to `127.0.0.1:<port>` and is
deployed by its own repo's GitHub Action. This folder owns the only Caddy config.

## Files

- `Caddyfile`: sites and routing. Add an app by copying one site block.
- `setup.sh`: installs Caddy, installs `Caddyfile` as `/etc/caddy/Caddyfile`
  (backing up the old one), and configures ufw. Safe to re-run.
- `deploy.sh`: copies `Caddyfile` to the droplet, validates it there and reloads
  Caddy. Run by `.github/workflows/deploy-proxy.yml` on every push to `main`
  that touches `proxy/` (or by hand from the Actions tab).

## New server

1. **DNS**: point each subdomain at the droplet's public IP (A record, plus AAAA
   if the droplet has IPv6). That's four names, including `birdgame-api`. A wildcard `*.hangrycats.online` also works. Wait
   until `dig +short brofence.hangrycats.online` returns the droplet IP, or the
   first certificate requests fail (Caddy retries, but Let's Encrypt rate
   limits failures). On Cloudflare, use "DNS only" (grey cloud).
2. **Proxy**: on the droplet, as root:

   ```sh
   git clone https://github.com/hangry-cats/public.git /opt/public
   bash /opt/public/proxy/setup.sh
   journalctl -u caddy -f        # watch certificates being issued
   ```

3. **Apps**: run each app repo's `deploy/setup-droplet.sh` once (it creates the
   service on its port), set its GitHub Action secrets, then push to its main
   branch to deploy.

## Firewall

`setup.sh` opens only SSH, 80/tcp, 443/tcp and 443/udp (HTTP/3) in ufw. Mirror
that in a DigitalOcean Cloud Firewall if you use one. Never open 8080-8083: the
apps bind to `127.0.0.1` and are reached only through Caddy. If an app ever runs
in Docker, publish it as `127.0.0.1:8081:...`, because Docker's iptables rules
bypass ufw.

## Changing routes

Edit `Caddyfile` and merge to `main`. The **Deploy proxy** GitHub Action
uploads it, runs `caddy validate` on the droplet (an invalid file never
replaces the running one), and reloads Caddy with no downtime. The previous
file is kept as `/etc/caddy/Caddyfile.prev`.

It uses the same repository secrets as the app repos (Settings > Secrets and
variables > Actions):

| Secret | Value |
| --- | --- |
| `DROPLET_HOST` | droplet IP or hostname |
| `DROPLET_SSH_KEY` | private key whose public half is in the droplet's `~/.ssh/authorized_keys` |
| `DROPLET_USER` | optional, defaults to `root` |

By hand: `DROPLET=root@<ip> bash proxy/deploy.sh`. Certificates live in
`/var/lib/caddy` and survive reloads and upgrades.

## Moving the existing droplet to this setup

Before this, Brofence (port 8080) and Bropush (port 8081) each wrote their own
Caddy config. The ports swap here, so do it in one go:

1. Merge the app PRs that drop Caddy and move the ports (bropush to 8080,
   brofence to 8081). Their next deploy rewrites the service port.
2. Run `setup.sh` from this folder (once; later Caddyfile changes deploy via the Action). It backs up the old `/etc/caddy/Caddyfile`
   and moves `/etc/caddy/Caddyfile.d` aside.
3. Check: `curl -sI https://brofence.hangrycats.online` and the same for the
   other two.

Any old domain that the previous Caddyfile served (for example
`brofence.online`) stops being served unless you add it as a site here, e.g.
`brofence.online { redir https://brofence.hangrycats.online{uri} }`.
