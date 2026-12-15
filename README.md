# dps — Coolify-Aware Docker Process Viewer

**English** | [Bahasa Indonesia](README.id.md)

`dps` is a single-file CLI for Linux servers running [Coolify](https://coolify.io). It maps every Docker container to the names you see in the Coolify panel and tells you, at a glance, which containers are reachable from the network.

- One file, Python 3 standard library only — no pip, no dependencies.
- Installs as a permanent command in `/usr/local/bin` (no `~/.bashrc` edits).
- Read-only: it only runs `docker ps` and `docker inspect`.

## Tools

| Command | Description | Guide |
| --- | --- | --- |
| `dps` | Maps running Docker containers to Coolify project/panel names, networks, and host exposure in one table. | [dps Guide](#the-problem) |
| `dnet` | Audits private Docker network isolation (`net-database`) and verifies host port bindings, external blocking, and internal DB reachability. | [dnet Guide](./docs/dnet.md) |

## The problem

Coolify names containers after random resource UUIDs:

```text
$ docker ps --format '{{.Names}}'
m8gw4kcs04oo0ckg4g8k8kss-094112837201
x4k8s0wco0kc8g0g4sws0ccc-101523145817
postgresql-ug0ock0wwo4s8w4c
redis-ws8kc0ggc44wg0s4
```

Which one is the production API? Which database is published on `0.0.0.0`? `docker ps` can't tell you — the answers are hidden in container labels, network settings and port bindings. `dps` reads all of that and prints one clear table.

## Example output

```text
$ dps
┌─────┬─────────┬────────────────┬──────────────────┬────────────────────────────┬──────────────────────┬──────────────────────────────────┐
│ ST  │ SERVER  │ PROJECT        │ PANEL NAME       │ CONTAINER                  │ NETWORK              │ ACCESS                           │
╞═════╪═════════╪════════════════╪══════════════════╪════════════════════════════╪══════════════════════╪══════════════════════════════════╡
│ UP  │ prod-01 │ acme-prod      │ api-backend      │ m8gw4kcs04oo0ckg4g8k8kss-… │ coolify,net-database │ PRIVATE (proxy)                  │
│ UP  │ prod-01 │ acme-prod      │ postgres-main    │ postgresql-ug0ock0wwo4s8w… │ net-database         │ LOCAL (:5432)                    │
│ UP  │ prod-01 │ acme-prod      │ web-frontend     │ x4k8s0wco0kc8g0g4sws0ccc-… │ coolify              │ PRIVATE (proxy)                  │
├─────┼─────────┼────────────────┼──────────────────┼────────────────────────────┼──────────────────────┼──────────────────────────────────┤
│ RST │ prod-01 │ acme-staging   │ redis-cache      │ redis-ws8kc0ggc44wg0s4     │ coolify              │ EXPOSE (:6379)                   │
├─────┼─────────┼────────────────┼──────────────────┼────────────────────────────┼──────────────────────┼──────────────────────────────────┤
│ UP  │ prod-01 │ internal-tools │ uptime-kuma      │ uptime-kuma-k0sw4og8c8gs   │ k0sw4og8c8gs         │ PRIVATE (proxy)                  │
├─────┼─────────┼────────────────┼──────────────────┼────────────────────────────┼──────────────────────┼──────────────────────────────────┤
│ UP  │ prod-01 │ coolify-sys    │ coolify          │ coolify                    │ coolify              │ EXPOSE (:8000)                   │
│ UP  │ prod-01 │ coolify-sys    │ coolify-sentinel │ coolify-sentinel           │ host                 │ EXPOSE (host-net)                │
│ UP  │ prod-01 │ coolify-sys    │ postgres         │ coolify-db                 │ coolify              │ PRIVATE (internal)               │
│ UP  │ prod-01 │ coolify-sys    │ redis            │ coolify-redis              │ coolify              │ PRIVATE (internal)               │
│ UP  │ prod-01 │ coolify-sys    │ soketi           │ coolify-realtime           │ coolify              │ EXPOSE (:6001,:6002)             │
│ UP  │ prod-01 │ coolify-sys    │ traefik          │ coolify-proxy              │ coolify              │ EXPOSE (:80,:443,:443/udp,:8080) │
└─────┴─────────┴────────────────┴──────────────────┴────────────────────────────┴──────────────────────┴──────────────────────────────────┘
 11 containers | EXPOSE: 5 | LOCAL: 1 | PRIVATE: 5 | host: prod-01
```

User projects are listed first (sorted by project, then panel name); Coolify's own containers are grouped at the bottom as `coolify-sys`. The table shrinks to fit your terminal width; use `-w` to see full values.

## Columns

| Column | Source (first non-empty value wins) |
| --- | --- |
| `ST` | Container state: `UP` running, `RST` restarting, `OFF` stopped/exited/paused/created |
| `SERVER` | Label `coolify.serverName` → server hostname |
| `PROJECT` | `coolify-sys` for Coolify system containers → label `coolify.projectName` → `com.docker.compose.project` → `-` |
| `PANEL NAME` | Label `coolify.resourceName` → `coolify.serviceName` → `coolify.name` → `com.docker.compose.service` → container name |
| `CONTAINER` | Real Docker container name |
| `NETWORK` | All attached Docker networks (comma-separated), or `host` for host networking |
| `ACCESS` | Network exposure, see below |

Coolify system containers are `coolify` and `coolify-*` (e.g. `coolify-db`, `coolify-redis`, `coolify-proxy`) that have no `coolify.projectName` label.

## The `ACCESS` column

| Value | Meaning | Reachable from the internet? |
| --- | --- | --- |
| `EXPOSE (host-net)` | Container uses `network_mode: host`; every port it listens on is opened directly on the server. | **Yes**, if the app listens on a public interface |
| `EXPOSE (:port,...)` | A port is published on `0.0.0.0`, `::`, an empty host IP, or any non-loopback host IP. | **Yes** (unless blocked by an external firewall) |
| `LOCAL (:port,...)` | Ports are published on `127.0.0.1` / `::1` only. | No — only from the server itself (or an SSH tunnel) |
| `PRIVATE (proxy)` | No published host port, but the container has proxy labels (`traefik.enable=true`, or Caddy labels). Traffic arrives through Coolify's proxy (domain/HTTPS). | Only via the proxy |
| `PRIVATE (internal)` | No published host port and no proxy labels. Reachable only by containers on the same Docker network. | No |

Notes:

- IPv4 and IPv6 bindings of the same port (`0.0.0.0:80` + `:::80`) are merged into one entry (`:80`). Non-TCP ports carry a suffix, e.g. `:443/udp`.
- If a container has both public and loopback ports, `EXPOSE` wins and only the public ports are listed.
- For stopped containers (`-a`), exposure is derived from the configured port bindings.

> **Security tip:** Docker publishes ports through its own iptables rules, which bypass `ufw`. A database showing `EXPOSE` is reachable from the internet even if `ufw` says otherwise. Use `dps expose` to audit a server in seconds.

## Requirements

- Linux (any distribution)
- Docker Engine with the `docker` CLI
- Python 3.8 or newer (`python3`), standard library only
- Permission to talk to the Docker socket (root, `sudo`, or membership of the `docker` group)
- `curl` or `wget` for the one-line installer

## Installation

### Quick install (one command)

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | bash
```

The installer:

1. validates `CMD_NAME` and checks for Python 3.8+ (warns if Docker is missing),
2. downloads `bin/dps` and verifies it (shebang, marker, Python syntax check),
3. installs it to `/usr/local/bin/dps` with mode `755` — directly as root, or via `sudo` when needed,
4. refuses to overwrite an existing file of the same name that is not `dps` (override with `FORCE=1`).

If you are not root and `sudo` is not available, it falls back to `~/.local/bin` and, only if that directory is not already in your `PATH`, adds a small marked block to `~/.bashrc` (removed again by the uninstaller).

### Manual install

From a clone:

```bash
git clone https://github.com/alfannite/alias-command-clfy.git
cd alias-command-clfy
./install.sh
```

Or without the installer:

```bash
sudo install -m 755 bin/dps /usr/local/bin/dps
dps --version
```

## Custom command name

Prefer another name (for example because `dps` collides with something else)? Set `CMD_NAME`:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | CMD_NAME=cps bash
```

```bash
# from a clone
CMD_NAME=cps ./install.sh
```

Rules for `CMD_NAME`: letters, digits, `.`, `_`, `-`; must start with a letter or digit; max 64 characters; no `/` and no `..` (path traversal is rejected). The help text and `--version` output use the installed name automatically.

## Usage cheat sheet

| Command | Description |
| --- | --- |
| `dps` | Show all running containers |
| `dps <keyword> [keyword...]` | Case-insensitive filter over all columns; every keyword must match |
| `dps -a` / `dps --all` | Include stopped containers (`OFF`) |
| `dps -w` / `dps --wide` | Wide mode: never truncate columns |
| `dps -v` / `dps --version` | Show version |
| `dps -h` / `dps --help` | Show help |

```bash
dps                    # everything that is running
dps expose             # only containers reachable from the network
dps net-database       # containers attached to the "net-database" network
dps prod postgres      # rows matching "prod" AND "postgres"
dps coolify-sys        # only Coolify's own containers
dps "private (proxy)"  # only containers served through the Coolify proxy
dps -a                 # include stopped containers
dps -a off             # only stopped containers
dps -w                 # full width, no truncation
dps -aw acme           # combine flags and filters
dps | less -S          # scroll a long list
```

Filters match substrings in any column, so `dps proxy` also matches a container named `coolify-proxy`. Quote a keyword to match an exact phrase.

Colors are enabled only when the output is a terminal (TTY) and are disabled when the `NO_COLOR` environment variable is set:

```bash
NO_COLOR=1 dps
```

## Update

Re-run the installer. It detects the existing installation and replaces it atomically:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | bash
```

If you installed under a custom name, pass the same `CMD_NAME` again:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/install.sh | CMD_NAME=cps bash
```

## Uninstall

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/uninstall.sh | bash
```

Without `CMD_NAME`, the uninstaller removes every copy of `dps` it finds in `/usr/local/bin` and `~/.local/bin` (under any name, identified by an internal marker). To remove only one specific name:

```bash
curl -fsSL https://raw.githubusercontent.com/alfannite/alias-command-clfy/main/uninstall.sh | CMD_NAME=cps bash
```

From a clone: `./uninstall.sh` (or `CMD_NAME=cps ./uninstall.sh`).

What it cleans:

- the installed executable(s), using `sudo` only when required;
- the marked `PATH` block in `~/.bashrc`, `~/.bash_aliases`, `~/.zshrc`, `~/.profile` (only present after a `~/.local/bin` fallback install);
- nothing else — files it does not recognise as `dps` are never deleted (unless `CMD_NAME` and `FORCE=1` are set). Manually written aliases are reported, not removed.

Manual uninstall:

```bash
sudo rm -f /usr/local/bin/dps
```

## Troubleshooting

| Message | Fix |
| --- | --- |
| `Docker CLI not found in PATH` | Install Docker Engine. |
| `Docker daemon is not running or unreachable` | `sudo systemctl start docker` |
| `Permission denied while accessing the Docker socket` | Run `sudo dps`, or `sudo usermod -aG docker "$USER"` and log in again. |
| `No running containers found` | Nothing is running; try `dps -a`. |
| Table lines wrap | Your terminal is very narrow; widen it or pipe through `less -S`. |

## License

[MIT](LICENSE)
