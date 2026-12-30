# One server, several projects

A server set up with `deploy/setup-server.sh` can run other projects beside Lookly. They do not get in each other's way, because:

- **One entrance for all of them.** Only one container publishes ports: the shared entrance in `/opt/edge`, a Caddy server (files from `deploy/edge/`). It listens on ports 80 and 443, obtains and renews the HTTPS certificate of every domain, redirects HTTP to HTTPS, and sends each domain to its project. A project never publishes a port of its own, so two projects can never fight over a port.
- **Each project is its own Compose project.** It has its own name (`name:` in its compose file; Lookly's is the environment's, set by `deploy/compose.sh` from `deploy/stack.sh`: `atlas` on staging, `lookly-production` in production), so its containers, networks and volumes are its own. Its database is on its own network, which other projects cannot reach.
- **Each project meets the entrance on a network of its own.** A project's entry container joins one extra network that the project creates and labels `edge.entrance=true` (Lookly's is `edge-lookly`). `/opt/edge/reload.sh` connects the entrance to every network with that label. The entrance can reach every project's entry container; no project can reach another's, because they share no network.
- **Site files name containers by `container_name`.** The entrance looks a name up on all of its networks at once. A `container_name` is unique on the server; a Compose service name (`caddy`, `app`, `web`) or a network alias is not, and could lead the entrance to another project's container.
- **One file per site.** A project's domain is one file in `/opt/edge/sites/`. `reload.sh <file>` checks the whole configuration with the new file before installing it; a mistake, such as a broken file or a domain used twice, is reported and `sites/` stays as it was. The running sites do not stop during a reload.
- **Bounded logs.** The setup sets Docker's default log limit to 5 × 10 MB per container (`/etc/docker/daemon.json`), so no project's log fills the disk.

```
visitor ──HTTPS──> /opt/edge (Caddy, ports 80/443)
                     ├─ lookly.uz      ──network edge-lookly──> lookly-caddy:80 (Lookly's Caddy) ─> api, web
                     └─ shop.example   ──network edge-shop────> shop-app:3000
```

On the server:

| Path | What |
|---|---|
| `/opt/edge/compose.yml`, `/opt/edge/Caddyfile` | The entrance (copied from `deploy/edge/` by the first setup, then left alone: it belongs to every project) |
| `/opt/edge/sites/*.caddy` | One file per site; `lookly.caddy` is Lookly's, installed by the setup |
| `/opt/edge/reload.sh` | Connects the entrance to the projects' networks, checks and applies the configuration (the setup installs the current version each time it runs) |
| `/opt/lookly` | Root's clone of this repository, with `deploy/server.env` (staging runbook: [`staging.md`](staging.md)) |

Limits of this layout:

- **IPv4 for visitors.** Visitors reach the entrance through Docker's port forwarding; over IPv6 every visitor arrives with the same internal address, so the setup refuses a domain with an AAAA record and browsers and apps use IPv4. A client that connects to the server's IPv6 address directly still gets in; it cannot pretend to be someone else, but all such clients share one rate limit.
- **One Lookly per server.** Its container name `lookly-caddy` and network `edge-lookly` are fixed; a second Lookly (such as staging beside production) needs its own server.
- **Lookly cleans up its own images only.** After each deployment and rollback it removes, one by one, images named exactly `lookly-api`, `lookly-web` or `lookly-backup` with a full commit id as the tag, except those of the last 5 releases and those a container uses ([ADR 0022](../adr/0022-servers-run-the-images-ci-tested.md)). It never prunes; other projects' images, unnamed images and build cache are for whoever looks after the server ("Disk and memory" below).

## Adding another project

The project needs a compose file whose entry container listens on plain HTTP inside Docker. Its domain's DNS **A** record must point at the server (and it must have no AAAA record).

1. **Its compose file:**
   - a `name:` of its own;
   - no `ports:` anywhere (a database that must be reached from the server itself may use `127.0.0.1:<port>:<port>`, never a bare port, which Docker would open to the internet past the firewall);
   - its entry container with a `container_name` no other container on the server has (the site file uses this name, never the service name), on a network of its own named `edge-<project>` with the label `edge.entrance: "true"`:

   ```yaml
   name: shop

   services:
     app:
       image: example/shop:1.0
       restart: unless-stopped
       container_name: shop-app
       networks:
         default:
         entrance:

   networks:
     entrance:
       name: edge-shop
       labels:
         edge.entrance: "true"
   ```

   Only the entry container joins `entrance`; the project's database and other services stay on `default`.

2. **Start it:** `sudo docker compose -f /opt/shop/compose.yml up -d`.

3. **Its site file**, written anywhere first, for example `/root/shop.caddy` (the name becomes the file's name in `sites/`: lower-case letters, digits, `.`, `_` and `-`, ending in `.caddy`):

   ```
   shop.example.com {
   	reverse_proxy shop-app:3000
   }
   ```

4. **Apply it:** `sudo /opt/edge/reload.sh /root/shop.caddy`. It connects the entrance to `edge-shop`, checks the configuration with the new file and installs it as `/opt/edge/sites/shop.caddy`. When it prints "configuration applied", the entrance obtains the certificate within a minute. A refused file is not installed; fix it and run the same command again.

The project sees each request with `X-Forwarded-For` set to the visitor's address (the entrance replaces whatever the visitor sent) and `X-Forwarded-Proto: https`. Lookly's own Caddy believes these headers only from Docker's private addresses (`TRUSTED_PROXIES=private_ranges` in `deploy/compose.server.yml`), and on `edge-lookly` only the entrance can send it any. A second project that also reads the visitor's address should trust the same range and nothing wider.

**Removing a project:**

1. Delete its site file and apply: `sudo rm /opt/edge/sites/shop.caddy && sudo /opt/edge/reload.sh`.
2. Disconnect the entrance from its network: `sudo docker network disconnect edge-shop edge-caddy-1` (otherwise `down` cannot delete the network, because the entrance still uses it).
3. `sudo docker compose -f /opt/shop/compose.yml down` (add `-v` only to delete its data).

## Looking after it

- **Certificates:** `sudo docker compose -f /opt/edge/compose.yml logs caddy`. When a domain does not point at the server, the entrance cannot get its certificate; the other sites keep working.
- **Disk and memory:** `df -h /` and `docker stats --no-stream`. Every project shares the server's memory and disk. Lookly builds nothing on the server. Its containers have memory limits (`LOOKLY_MEM_*` in `deploy/server.env`: PostgreSQL 1200 MB, the worker 900, the API 700, the website 350, Caddy 128; while they run, the backup 512 and the migrations 256). Together that is 3278 MB, and 3790 MB while a backup runs: tight on a server with 4 GB, which also has the system, Docker and the entrance to feed, and with no room for another project. The limits of the worker and the API are measured ([ADR 0022](../adr/0022-servers-run-the-images-ci-tested.md)); those of PostgreSQL, the website, Caddy and the backup are not yet: watch them with `docker stats` after the first days. A container that reaches its limit is stopped and started again alone. On a server with other projects, or with less than 4 GB, set lower values; `sudo deploy/server-env-check.sh deploy/server.env` checks them and `sudo deploy/compose.sh up -d` applies them (a restart). Give the other projects limits too. Images and build cache left by the time when Lookly was built on the server (before ADR 0022) can go once by hand, when no other project builds here: `sudo docker builder prune -f`, then `sudo docker image ls` and `sudo docker image rm` for the images of that time (`lookly-api:latest`, `lookly-backup:latest`, `atlas-web`).
- **Changing a project's entrance network** in its compose file (name, labels, options): Compose must delete and create the network again, which Docker refuses while the entrance is connected. Disconnect it first (`sudo docker network disconnect edge-lookly edge-caddy-1`), run the project's `up` (for Lookly: Deploy, or `deploy/compose.sh up -d`), then `sudo /opt/edge/reload.sh`.
- **A project's network made anew** (after its `down` and `up`): the entrance loses its connection to it and that site answers 502 until `sudo /opt/edge/reload.sh` connects it again. Lookly's deployment runs `reload.sh` itself.
- **Changing the entrance itself** (`/opt/edge/Caddyfile` or `compose.yml`): edit the file on the server, then `sudo /opt/edge/reload.sh`. A changed `compose.yml` recreates the entrance container, which stops every site for a few seconds; `reload.sh` then connects it to the projects' networks again. `deploy/edge/` in this repository is only the starting copy; later changes to `compose.yml` or `Caddyfile` there do not reach a server that already has an entrance.
- **What the entrance's log leaves out:** the log filter at the top of `Caddyfile` removes the Telegram webhook's secret and the values of the query parameters `token` and `sig` from the lines about failed requests, and keeps the path (`deploy/caddy-log-test.sh` checks it for the entrance and for Lookly's own Caddy). A server whose entrance is older than 2026-12-30 gets it by hand, once: keep a copy of `/opt/edge/Caddyfile` (other projects may have settings in it), put the block between the braces at the top of `deploy/edge/Caddyfile` into it, then `sudo /opt/edge/reload.sh`.

## Installing the entrance by hand

The setup script does this; on a server without it (as root, with Docker installed and ports 80 and 443 free):

```bash
install -d -m 755 /opt/edge /opt/edge/sites
install -m 644 deploy/edge/compose.yml deploy/edge/Caddyfile /opt/edge/
install -m 755 deploy/edge/reload.sh /opt/edge/
/opt/edge/reload.sh
```

Tested here on 2026-12-07 with the entrance, Lookly's server stack and a second project on one Docker host: a domain reached Lookly's API and website through the entrance; no project published a port; the second project could not resolve or reach `lookly-caddy`, and a second container named `lookly-caddy` was refused; `reload.sh` installed a valid file and refused a broken file and a domain used twice (one change at a time: a second run waits for the first), leaving `sites/` unchanged, while the running site kept answering; the sites survived a restart of the entrance, and after the entrance was recreated they answered 502 until `reload.sh` connected it again. Caddy with Lookly's forwarding settings passed on a visitor's address reported by a trusted proxy and replaced one reported by anybody else. On the staging server (2026-12-07) the entrance obtained a real certificate for `lookly.uz` and serves Lookly over HTTPS. No second project ran there then; since at least 2026-12-30 the server also runs other projects of the owner (which ones, and whether they use this entrance, is not recorded here yet): a restart or a change to `/opt/edge` concerns them too.
