# dnet — Coolify Private Network & Database Isolation Auditor

`dnet` (`/usr/local/bin/dnet`) is a companion Python CLI for Linux servers running [Coolify](https://coolify.io). It inspects a private Docker bridge network (default: `net-database`) and runs active isolation and reachability checks against every attached database container.

## Overview & purpose

[`dps`](../README.md) gives you passive visibility into running containers, Coolify project/panel names, networks, and Docker port bindings. `dnet` complements `dps` with **active verification** for private database networks:

- **Maps network members** to their Coolify metadata (`coolify.projectName`, `coolify.name`), internal IPv4 addresses, and role (`DATABASE`, `PROXY`, `APP / UI`).
- **Checks host port exposure** with `ss -tulnp` to catch database ports bound to `0.0.0.0` or `[::]` (which bypass `ufw` via Docker's iptables rules).
- **Tests external isolation** from the default Docker `bridge` network using an ephemeral `alpine` container so you know whether another non-member container can reach the database IP/port.
- **Tests internal reachability** from inside `net-database` using an ephemeral `alpine` container and container hostname resolution (`nc -zv -w 2`), verifying that application containers on the private network can connect.

## Prerequisites

- **Linux** (any distribution with `iproute2` / `ss`)
- **Python 3.8+** (`python3`, standard library only)
- **Docker Engine** with the `docker` CLI and permission to access the Docker socket (root, `sudo`, or `docker` group)
- **`iproute2`** providing the `ss` command (pre-installed on most distributions; install via `sudo apt install -y iproute2` on Debian/Ubuntu if missing)
- **`alpine` Docker image** for ephemeral `nc` network probes:

```bash
docker pull alpine:latest
```

## Installation & setup

If you have the `dnet` script ready locally, install it into `/usr/local/bin/dnet` and mark it executable:

```bash
sudo install -m 755 dnet /usr/local/bin/dnet
```

Or, if `/usr/local/bin/dnet` is already on the server, ensure it is executable:

```bash
sudo chmod +x /usr/local/bin/dnet
```

Verify the command is available in `PATH`:

```bash
which dnet
```

### Optional shell alias

If you prefer a shorter alias such as `dbtest`, register it in `~/.bashrc` and reload your shell:

```bash
echo "alias dbtest='dnet'" >> ~/.bashrc
source ~/.bashrc
```

## Configuration

`dnet` is configured directly at the top of `/usr/local/bin/dnet`. Edit `NET_NAME` to target a different Docker network or adjust `DB_PORTS` if your stack uses additional database engines or custom ports:

```python
# Target Docker bridge network to audit
NET_NAME = "net-database"

# Database container ports to probe (MySQL/MariaDB, PostgreSQL, Redis)
DB_PORTS = {
    "mysql": 3306,
    "postgres": 5432,
    "redis": 6379,
}
```

> **Note:** After changing `NET_NAME` or `DB_PORTS` in `/usr/local/bin/dnet`, no daemon restart is required — the updated values take effect on the next `dnet` run.

## Usage & sample output

Run `dnet` directly (or with `sudo` if your user is not in the `docker` group):

```bash
dnet
```

Example output on a Coolify host with an isolated `net-database` network:

```text
$ dnet
┌──────────┬────────────────┬───────────────┬────────────────────────────┬────────────┬───────────────┬────────────────┬────────────────┐
│ ROLE     │ PROJECT        │ PANEL NAME    │ CONTAINER                  │ IP         │ HOST PORT     │ OUTSIDE NET    │ INSIDE NET     │
╞══════════╪════════════════╪═══════════════╪════════════════════════════╪════════════╪═══════════════╪════════════════╪════════════════╡
│ DATABASE │ acme-prod      │ postgres-main │ postgresql-ug0ock0wwo4s8w… │ 172.20.0.2 │ SAFE (Closed) │ BLOCKED (Safe) │ REACHABLE (OK) │
│ DATABASE │ acme-prod      │ mariadb-app   │ mariadb-k4s9d2m1p0q8       │ 172.20.0.3 │ SAFE (Closed) │ BLOCKED (Safe) │ REACHABLE (OK) │
│ DATABASE │ acme-staging   │ redis-cache   │ redis-ws8kc0ggc44wg0s4     │ 172.20.0.4 │ SAFE (Closed) │ BLOCKED (Safe) │ REACHABLE (OK) │
├──────────┼────────────────┼───────────────┼────────────────────────────┼────────────┼───────────────┼────────────────┼────────────────┤
│ APP / UI │ acme-prod      │ api-backend   │ m8gw4kcs04oo0ckg4g8k8kss-… │ 172.20.0.5 │ -             │ -              │ -              │
│ APP / UI │ internal-tools │ pgadmin       │ pgadmin-r7t2y9u1i3o5       │ 172.20.0.6 │ -             │ -              │ -              │
├──────────┼────────────────┼───────────────┼────────────────────────────┼────────────┼───────────────┼────────────────┼────────────────┤
│ PROXY    │ coolify-sys    │ traefik       │ coolify-proxy              │ 172.20.0.7 │ -             │ -              │ -              │
└──────────┴────────────────┴───────────────┴────────────────────────────┴────────────┴───────────────┴────────────────┴────────────────┘
 subnet: 172.20.0.0/16 | members: 6 | isolated DBs: 3/3 | host: prod-01
```

## Status & column reference

### Table columns

| Column | Description |
| --- | --- |
| `ROLE` | Member category inferred from ports and container metadata: `DATABASE` (`3306`, `5432`, `6379`), `PROXY` (`coolify-proxy` / Traefik), or `APP / UI` (internal apps and database admin panels). |
| `PROJECT` | Coolify project name from label `coolify.projectName` (or `coolify-sys` for `coolify-proxy`). |
| `PANEL NAME` | Coolify resource/service name from label `coolify.name`. |
| `CONTAINER` | Docker container name attached to the target network. |
| `IP` | Container's internal IPv4 address inside the target network. |
| `HOST PORT` | Result of `ss -tulnp` checking whether the database port is bound on `0.0.0.0` or `[::]`. |
| `OUTSIDE NET` | Result of probing the database's internal IP and port via `nc -zv -w 2` from an ephemeral `alpine` container on the default `bridge` network. |
| `INSIDE NET` | Result of probing the database by container hostname via `nc -zv -w 2` from an ephemeral `alpine` container inside `net-database`. |

### Audit status badges

| Column | Status | Meaning |
| --- | --- | --- |
| `HOST PORT` | `SAFE (Closed)` | The database port is not listening on `0.0.0.0` or `[::]` on the host. |
| `HOST PORT` | `LEAKED!` | The database port is bound to `0.0.0.0` or `[::]` on the host and may be exposed to the internet, bypassing `ufw`. |
| `OUTSIDE NET` | `BLOCKED (Safe)` | A container on the default `bridge` network cannot reach the database IP and port. |
| `OUTSIDE NET` | `OPEN (Danger!)` | A container outside `net-database` successfully connected to the database IP/port. |
| `INSIDE NET` | `REACHABLE (OK)` | Internal DNS and TCP connectivity to the database work inside `net-database`. |
| `INSIDE NET` | `UNREACHABLE` | Containers inside `net-database` could not connect to the database hostname/port (container stopped, wrong port, or service not listening). |

Non-database containers (`PROXY` and `APP / UI`) display `-` in the three database audit columns.

## Security notes & troubleshooting

### Why `coolify-proxy` appears in `net-database`

If you attach an admin panel (such as `pgAdmin`, `phpMyAdmin`, or `Redis Insight`) to `net-database` and assign it a domain in Coolify, Coolify may connect `coolify-proxy` (Traefik) to that network so the proxy can reach the UI container.

- `coolify-proxy` itself only forwards traffic for containers with explicit proxy labels (such as `traefik.enable=true`), **not** raw database containers.
- Keep `coolify-proxy` out of `net-database` unless a container in that network genuinely requires HTTP/HTTPS routing through Traefik; otherwise, attach your web UI container to both `coolify` (for proxy routing) and `net-database` (for database access).

### Fixing a `LEAKED!` host port in Coolify

If `dnet` reports `LEAKED!` on a database container:

1. Open the database resource in the Coolify dashboard.
2. Go to **Configuration** → **General** (or **Network** / **Proxy** settings depending on your Coolify version).
3. Uncheck **Make it publicly available** (and clear any public port mapping if present).
4. **Save** and **Restart** / **Redeploy** the database container.
5. Re-run `dnet` (and `dps`) to confirm `HOST PORT` shows `SAFE (Closed)` and `ACCESS` shows `PRIVATE (internal)`.

### Protecting database admin UIs (`pgAdmin`, `phpMyAdmin`, `Redis Insight`)

Because admin UIs sit inside `net-database` with direct network access to your databases, exposing them on a public domain creates a high-value target even when the database ports themselves are closed:

- Place any public domain pointing to `pgAdmin`, `phpMyAdmin`, or `Redis Insight` behind **Zero Trust authentication** (for example, Cloudflare Access / Tailscale / WireGuard VPN) or strict **IP allowlisting** at the proxy or firewall layer.
- Turn off or stop admin UI containers when they are not actively needed.

### Common errors

| Symptom | Cause & fix |
| --- | --- |
| `Network 'net-database' not found` | The target network does not exist on this host. Create it (`docker network create net-database`) or update `NET_NAME` in `/usr/local/bin/dnet`. |
| `ss: command not found` | `iproute2` is missing. Install it with `sudo apt install -y iproute2` (Debian/Ubuntu) or `sudo dnf install -y iproute` (RHEL/Fedora). |
| `Permission denied` on Docker socket | Run `sudo dnet` or add your user to the `docker` group (`sudo usermod -aG docker "$USER"` and log back in). |
| `OUTSIDE NET` or `INSIDE NET` fails to start `alpine` | Pull the image manually first with `docker pull alpine:latest`, and verify Docker DNS/internet access on the host. |
| `INSIDE NET` shows `UNREACHABLE` | Verify the database container is healthy and listening on the expected port inside the container (`docker logs <container>`). |
