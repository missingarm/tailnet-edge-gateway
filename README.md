# tailnet-edge-gateway

**Expose self-hosted home services to the internet without opening a single port at home.**

A small VPS acts as the public front door: **Caddy** terminates HTTPS and forwards traffic over a private **WireGuard tailnet** run by your own **headscale** control server, with an embedded DERP relay. Your home server makes only outbound connections, so it stays invisible to the internet.

```mermaid
flowchart LR
    U[🌐 Internet] -->|HTTPS 443| C
    subgraph VPS["☁️ Edge VPS"]
      C[Caddy<br/>auto-HTTPS] --> H[headscale<br/>control + DERP]
    end
    subgraph HOME["🏠 Home server"]
      S1[n8n] ; S2[Nextcloud] ; S3[Vaultwarden] ; S4[Jellyfin]
    end
    C ==>|WireGuard tunnel| HOME
    D[🔐 Your devices] -. tailnet login .-> H
    D ==>|peer-to-peer| HOME
```

## Why

| Problem | How this solves it |
|---|---|
| CGNAT / no public IP at home | The home node dials *out* to the tailnet. No inbound port needed |
| Port-forwarding exposes your home IP | Only the VPS IP is public |
| Depending on a SaaS control plane | headscale is self-hosted. You own the keys and the node list |
| Blocked UDP on some networks | Embedded DERP relay on the VPS as fallback |

## Security model

- **Least privilege ACL**: the VPS (`tag:edge`) can reach **only** the published service ports on the home node (`tag:home`). A compromised VPS cannot SSH into your home network. See [`acl.hujson`](headscale/templates/acl.hujson).
- **Private webhooks**: n8n `/webhook/*` returns `403` unless the request comes from inside the tailnet.
- **Host hardening** ([`harden-host.sh`](scripts/harden-host.sh)): SSH keys only, fail2ban with incremental bans, ufw default-deny, journald size cap, unattended security upgrades.
- **Nothing bound publicly** except 80/443 (Caddy) and 3478/udp (STUN). headscale's API listens on localhost only.

## Requirements

- A VPS (2 vCPU / 2 GB is plenty) running Debian 12+ with Docker
- A domain with DNS you control
- A home server (Raspberry Pi 5 works great). See [pi5-selfhosted-stack](https://github.com/missingarm/pi5-selfhosted-stack)

## Deploy

**1. DNS.** Point these A records at the VPS IP:
`hs.example.com`, `n8n.example.com`, `nextcloud.example.com`, `vault.example.com`, `jellyfin.example.com`, `requests.example.com`

**2. Harden the VPS** (as root, after adding your SSH key):
```bash
git clone https://github.com/missingarm/tailnet-edge-gateway && cd tailnet-edge-gateway
sudo bash scripts/harden-host.sh
```

**3. Configure:**
```bash
cp .env.example .env && nano .env
bash scripts/render-config.sh
nano headscale/config/acl.hujson     # set your username
```

**4. Start headscale and create your user:**
```bash
docker compose up -d headscale
docker exec headscale headscale users create admin
```

**5. Join the VPS itself to the tailnet** (so Caddy can reach home):
```bash
curl -fsSL https://tailscale.com/install.sh | sh
docker exec headscale headscale preauthkeys create --user <USER_ID> --tags tag:edge --expiration 1h
sudo tailscale up --login-server https://hs.example.com --authkey <KEY>
```
(`headscale users list` shows the numeric user ID.)

**6. Join the home server** the same way with `--tags tag:home`, then put its `tailscale ip -4` into `HOME_NODE_IP` in `.env`.

**7. Start Caddy:**
```bash
docker compose up -d caddy
docker compose logs -f caddy      # watch certificates get issued
```

## Verify

```bash
docker exec headscale headscale nodes list         # both nodes online
tailscale ping <home-node>                         # "via DERP" or direct
curl -I https://nextcloud.example.com              # 200/302 from the home node
curl -s -o /dev/null -w '%{http_code}\n' https://n8n.example.com/webhook/test   # 403 from internet
```

## Adding a service

Add a block to the [`Caddyfile`](caddy/Caddyfile), open the port in the ACL, and reload:
```caddy
grafana.{$BASE_DOMAIN} {
	import headers
	import home 3000
}
```
```bash
docker compose exec caddy caddy reload --config /etc/caddy/Caddyfile
docker compose restart headscale   # after ACL changes
```

## Structure

```
├── docker-compose.yml          # caddy + headscale
├── .env.example                # all site-specific values
├── caddy/Caddyfile             # routes, headers, webhook lockdown
├── headscale/templates/        # config.yaml + acl.hujson
└── scripts/
    ├── harden-host.sh          # SSH / fail2ban / ufw / journald
    └── render-config.sh        # .env → headscale config
```

## Credits

Maintained by [@missingarm](https://github.com/missingarm), with contributions from [@Alh1nai](https://github.com/Alh1nai). Part of the [homelab](https://github.com/missingarm/homelab).

## License

MIT
