# One server, several projects

A server set up with `deploy/setup-server.sh` can run other projects beside Lookly. They do not get in each other's way, because:

- **One entrance for all of them.** Only one container publishes ports: the shared entrance in `/opt/edge`, a Caddy server (files from `deploy/edge/`). It listens on ports 80 and 443, obtains and renews the HTTPS certificate of every domain, redirects HTTP to HTTPS, and sends each domain to its project over the Docker network `edge`. A project never publishes a port of its own, so two projects can never fight over a port.
- **Each project is its own Compose project.** It has its own name (`name:` in its compose file; Lookly's is `atlas`), so its containers, network and volumes are its own. Its database is on its own network, which other projects cannot reach. Only the container a project chooses as its entry point joins `edge`.
- **One file per site.** A project's domain is one file in `/opt/edge/sites/`. Adding, changing or removing one goes through `/opt/edge/reload.sh`, which checks the whole configuration before applying it. A mistake, such as a broken file or a domain used twice, is reported and nothing changes. The running sites do not stop during a reload.
- **Bounded logs.** The setup sets Docker's default log limit to 5 × 10 MB per container (`/etc/docker/daemon.json`), so no project's log fills the disk.

```
visitor ──HTTPS──> /opt/edge (Caddy, ports 80/443)
                     ├─ lookly.uz      ──network edge──> lookly:80  (Lookly's Caddy) ─> api, web
                     └─ other.example  ──network edge──> other-app:3000
```

On the server:

| Path | What |
|---|---|
| `/opt/edge/compose.yml`, `/opt/edge/Caddyfile` | The entrance (copied from `deploy/edge/` by the first setup, then left alone: it belongs to every project) |
| `/opt/edge/sites/*.caddy` | One file per site; `lookly.caddy` is Lookly's, written by the setup |
| `/opt/edge/reload.sh` | Checks and applies the entrance's configuration |
| `/opt/lookly` | Root's clone of this repository, with `deploy/server.env` (staging runbook: [`staging.md`](staging.md)) |

## Adding another project

The project needs a compose file whose entry container listens on plain HTTP inside Docker. Its domain's DNS **A** record must point at the server.

1. **Its compose file:**
   - a `name:` of its own;
   - no `ports:` anywhere (a database that must be reached from the server itself may use `127.0.0.1:<port>:<port>`, never a bare port, which Docker would open to the internet past the firewall);
   - its entry container on the network `edge` with an alias no other project uses:

   ```yaml
   name: shop

   services:
     app:
       image: example/shop:1.0
       restart: unless-stopped
       networks:
         default:
         edge:
           aliases:
             - shop-app

   networks:
     edge:
       external: true
   ```

2. **Start it:** `sudo docker compose -f /opt/shop/compose.yml up -d`.

3. **Its site file**, `/opt/edge/sites/shop.caddy`:

   ```
   shop.example.com {
   	reverse_proxy shop-app:3000
   }
   ```

4. **Apply it:** `sudo /opt/edge/reload.sh`. When it prints "configuration applied", the entrance obtains the certificate within a minute.

The project sees each request with `X-Forwarded-For` set to the visitor's address (the entrance replaces whatever the visitor sent) and `X-Forwarded-Proto: https`. Lookly's own Caddy believes these headers only from Docker's private addresses (`TRUSTED_PROXIES=private_ranges` in `deploy/compose.server.yml`). A second project that also reads the visitor's address should trust the same range and nothing wider.

**Removing a project:** delete its site file, run `sudo /opt/edge/reload.sh`, then `sudo docker compose -f <its compose file> down` (add `-v` only to delete its data).

## Looking after it

- **Certificates:** `sudo docker compose -f /opt/edge/compose.yml logs caddy`. When a domain does not point at the server, the entrance cannot get its certificate; the other sites keep working.
- **Disk and memory:** `df -h /` and `docker stats --no-stream`. Every project shares the server's memory. Lookly builds its images on the server, which needs about 4 GB while it builds.
- **Changing the entrance itself** (`/opt/edge/Caddyfile` or `compose.yml`): edit the file on the server, then `sudo /opt/edge/reload.sh`. A changed `compose.yml` recreates the entrance container, which stops every site for a few seconds. `deploy/edge/` in this repository is only the starting copy; later changes to it do not reach a server that already has an entrance.

Tested here on 2026-12-07 with the entrance and Lookly's server stack on one Docker host: a domain reached Lookly's API and website through the entrance; Lookly published no port; `reload.sh` applied a valid change and refused a broken file and a domain used twice, while the running site kept answering. Caddy with Lookly's forwarding settings passed on a visitor's address reported by a trusted proxy and replaced one reported by anybody else. HTTPS with a real certificate was not part of that test, because it needs the real server and its domain.
