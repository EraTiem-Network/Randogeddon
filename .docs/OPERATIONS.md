# Randogeddon: running the server

Setting up, deploying and updating a server. The README has the overview, `.env.example` every setting of `.env`.

## Building

```sh
git clone <this repo> /srv/randogeddon && cd /srv/randogeddon
cp .env.example .env                              # its comments say what each setting is
install -d -o 1000 -g 1000 data minecraft         # before the first start, or Docker makes them root's
docker compose build                              # BuildKit (docker buildx)
```

- Too little memory on the server: build elsewhere and send the images (the gateway's tag is the Archipelago release):

  ```sh
  docker save randogeddon-tracker:latest randogeddon-gateway:0.6.8 \
    randogeddon-minecraft-dig-1.19.4-archipelago:latest randogeddon-moderator:latest | ssh you@server docker load
  ```
- **Base images come by a moving tag alone, on purpose**: no digests, no exact versions. A version stays only where
  one is needed (`postgres:18-alpine`; the Playwright image of the measurement, whose Python package must match).
- **Packages are pinned with hashes**, a build stops when one doesn't fit:
  `archipelago/requirements-<AP_VERSION>.lock` (`.git.txt`: packages from a git repository, by commit; `.newer.lock`:
  kept newer than Archipelago's pin), `web/package-lock.json`, `elixir/mix.lock`, `bridge/go.sum`,
  `moderator/requirements.lock`; the moderator's models by their revision and SHA-256 in the `Dockerfile`.
- The tracker's image has the web app in `/app/web` (`WEB_DIR`) and serves it at `/`; more in
  [development](DEVELOPMENT.md#the-web-app).

## Traefik and DNS

- **DNS:** `randogeddon.eratiem.net` and `*.randogeddon.eratiem.net` point at the server.
- **The wildcard certificate** needs a cert resolver with the DNS challenge, e.g. `dnsChallenge: {provider: cloudns}`.
  In ClouDNS: a sub-user for this zone only (*API Sub-Users*: a password of letters and digits, *Read and write*,
  limits 0 but one zone; the server's IPv4 **and** IPv6 allowed; the zone delegated to it). `CLOUDNS_SUB_AUTH_ID` and
  `CLOUDNS_AUTH_PASSWORD` go into Traefik's environment (e.g. a systemd drop-in with `EnvironmentFile=`, mode 600).
- **Port 38281 for web pages:** a client that is a web page (archipelago.js) can't use port 443 and falls back to
  38281. So Traefik needs an entry point there (static configuration: `archipelago: {address: ":38281"}`, with
  `websecure`'s timeouts), the port open in the firewall, and the entry point on the game servers' router.
- **Traefik on the same Docker host:** `COMPOSE_FILE=docker-compose.yml:docker-compose.traefik.yml` and

  | Setting | Default | |
  |---|---|---|
  | `TRAEFIK_NETWORK` | `traefik` | its Docker network |
  | `TRAEFIK_ENTRYPOINT` | `websecure` | the entry point |
  | `TRAEFIK_AP_ENTRYPOINTS` | as above | the game servers', best `websecure,archipelago` |
  | `TRAEFIK_CERTRESOLVER` | `letsencrypt` | the dashboard's certificate |
  | `TRAEFIK_DNS_CERTRESOLVER` | `letsencrypt-dns` | the wildcard certificate (DNS challenge) |
- **Traefik elsewhere** (file provider): `docker-compose.proxy.yml` publishes 38281 and 8000; the routers:

```yaml
http:
  routers:
    randogeddon-ap:                     # every session's game server: the gateway (WebSocket)
      rule: "HostRegexp(`^[a-z0-9-]+[.]randogeddon[.]eratiem[.]net$`)"   # [.]: no escaping in YAML's quotes
      entryPoints: [websecure, archipelago]   # archipelago: 38281, for web pages (above)
      service: randogeddon-ap           # http://<vm>:38281
      middlewares: [randogeddon-ap-rate]
      tls: &randogeddon-tls
        certResolver: letsencrypt-dns
        domains: [{main: "randogeddon.eratiem.net", sans: ["*.randogeddon.eratiem.net"]}]
    randogeddon:                        # the dashboard: the tracker (SSE)
      rule: "Host(`randogeddon.eratiem.net`)"
      entryPoints: [websecure]
      service: randogeddon              # http://<vm>:8000
      tls: *randogeddon-tls
    randogeddon-http:                   # plain HTTP to HTTPS
      rule: "HostRegexp(`^([a-z0-9-]+[.])?randogeddon[.]eratiem[.]net$`)"
      entryPoints: [web]
      middlewares: [web-to-websecure]
      service: noop@internal
  middlewares:
    randogeddon-ap-rate:                # new connections per address (an IPv6 /64 as one): 100 at once, then 2 a second
      rateLimit: {average: 2, burst: 100, sourceCriterion: {ipStrategy: {ipv6Subnet: 64}}}
```

## Settings worth knowing

- **`TRUSTED_PROXIES`** (addresses or CIDR ranges, comma-separated): whose `X-Forwarded-For` the tracker and the
  gateway believe for their limits per address. Unset: everyone's. Both server overlays require it and `BASE_DOMAIN`:
  the address Traefik's host reaches the VM from (proxy), Traefik's address on its network (Traefik overlay).
- **`PUBLISH_ADDRESS`** (proxy overlay, default `0.0.0.0`): where 38281 and 8000 are published; best the VM's address
  on Traefik's network. `docker-compose.local.yml` is for this machine only (a mail catcher without a login): never on
  a reachable server.
- **`TOTP_KEY`** (required, `openssl rand -base64 32`) encrypts the two-factor secrets. **Keep it with the backups**:
  without it every two-factor login is lost. Unset until 0.27.5, the tracker made a key file; its content is the key:
  `docker run --rm -v randogeddon_tracker-state:/state alpine cat /state/totp.key`.
- **Database logins:** the tracker's role owns the tables, the gateway's has only what it needs; `database-roles`
  makes both before each start. `TRACKER_DB_USER` (`randogeddon_tracker`), `GATEWAY_DB_USER` (`randogeddon_gateway`),
  `TRACKER_DB_PASSWORD` and `GATEWAY_DB_PASSWORD` (`openssl rand -hex 32`; unset: derived from `POSTGRES_PASSWORD` and
  `INTERNAL_TOKEN`). The superuser's name, or one name for both, is refused and the tracker doesn't start
  (`docker compose logs database-roles`). A renamed gateway role leaves the old one:
  `DROP OWNED BY <old>; DROP ROLE <old>`.
- **The database by hand:** `docker compose exec postgres psql -U randogeddon`; the superuser can log in only there.
  For the programs a statement ends after 20 s, a wait for a lock after 5 s (not in a migration). `POSTGRES_MEMORY`:
  `1g`.
- **Mail:** `MAIL_HOST`, `MAIL_USER`, `MAIL_PASSWORD`, `MAIL_FROM`; `MAIL_ADDRESS`: an internal address to connect to
  when the public one leads back to this host. Without `MAIL_HOST` whole mails, with their links, go to the tracker's
  log (local testing only) and the forgotten-password page isn't offered.
- **Hosted Minecraft** needs both `MINECRAFT_EULA=true` (you accept Mojang's EULA for every hosted server) and
  `MINECRAFT_TOKEN` (`openssl rand -hex 32`, not `INTERNAL_TOKEN`'s; the deploy sets a missing one).
  `MINECRAFT_SERVERS` (1) run at once, `MINECRAFT_MEMORY` (`3500m`) is for all together. `minecraft/` must stay
  outside `data/`, which the gateway can write.
- **Avatars** need `MODERATOR_KEY` (`openssl rand -hex 32`, not `INTERNAL_TOKEN`'s; the deploy sets a missing one, so
  an existing server has nothing to add): between the tracker and the `moderator` container, which checks each upload
  on this server, has no way out and stores nothing. Unset, uploading isn't offered; when it doesn't answer within
  10 s, an upload is refused (*try again later*), never shown unchecked. `MODERATOR_MEMORY` is `768m`.
  `docker compose logs moderator` says *taken* or *refused* with the reason, the tracker's log whose it was.
- **`GATEWAY_MEMORY`** (`5g`): the gateway, game servers, generations and PopTrackers together. Out of memory, a
  generation or game server ends before the gateway.
- **The gateway's users:** the gateway is uid 1000 and owns `data/`; Archipelago's processes (APWorld code) are uid
  1100. Each of them is shut in (`archipelago/confine.py`, Landlock and seccomp) to its own session's folder and the
  network its work needs: a game server takes connections on its port, PopTracker opens one to the gateway, a
  generation has none (unless a slot plays Final Fantasy Mystic Quest, whose world asks a web service for shuffled
  maps). All of it needs Linux 6.12; the gateway's log says at its start what an older kernel leaves open.
  `docker compose exec gateway …` is root: use `-u randogeddon` or
  `-u archipelago`. Keep `init: false` there (the image's own tini is process 1). Before going back to a version
  before 0.23.2.1: `chown -R 1000:1000 data/`.
- **The browser's side:** over HTTPS the login cookie is `__Host-randogeddon_session` (`randogeddon_session` over
  HTTP). A change sent from another site's page is refused (403 `OTHER_SITE`, by `Origin` or `Sec-Fetch-Site`).

## PopTracker and the tracker packs

The gateway's image has a pinned PopTracker (`/opt/poptracker/`, GPL-3.0-only, its source in
`/opt/poptracker/source/`), which works out the tracker packs' own logic. One runs for each slot that has a pack in
use and checks left, or its game map open, while the session's game server is awake. It never starts or wakes one.

| Setting | Default | |
|---|---|---|
| `POPTRACKERS_AT_ONCE` | 8 | at most; a slot beyond it keeps Randogeddon's own logic |
| `POPTRACKER_IDLE_MINUTES` | 10 | it ends this long after the last question for its slot |
| `POPTRACKER_FPS` | 4 | frames a second (1 to 30) |
| `POPTRACKER` | the image's | the program; empty: off (not passed on by the compose file) |
| `POPTRACKER_PORT` | 0 | its way in, on 127.0.0.1 in the container; 0: any free port (not passed on either) |

- **Memory:** 140 to 190 MB each is usual, a pack with large images up to 500 MB: plan `GATEWAY_MEMORY` for
  `POPTRACKERS_AT_ONCE` of them.
- **Files:** `data/poptracker/` (homes and the packs' copies) is made anew at each start of the gateway;
  `data/trackerpacks/<id>/items/` holds a pack's item images. When those can't be made, the pack list says so.
- **No internet, on purpose:** it runs with `SSL_CERT_FILE` and `SSL_CERT_DIR` naming nothing, else it asks for pack
  updates on its console without end. `HTTP: SSL handshake failed` in its output is right. A newer pack is uploaded in
  the admin panel.
- **It only reads:** it reaches the game server through the gateway, without knowing the room's password; what it
  would send is dropped (`PopTracker for <session>/<slot>: <kind> not passed on`).
- **When one fails:** `docker compose logs gateway | grep 'PopTracker for <session>/<slot>'` shows why, its output's
  line counts and last lines. It is tried again after 1, 2, 4, 8, 16, then 30 minutes; the count starts anew after a
  run of 10 minutes, with another pack or variant, or after an hour without a failure.
- **Randogeddon's own connections** to a game server use the WebSocket path `/randogeddon-own`, whose joins and parts
  `serve.py` doesn't announce. It must be the same in the gateway's `game_server.ex`, the tracker's
  `tracker_service.ex` and `archipelago/serve.py` (`OWN_PATH`).
- **Which logic counts** a slot's available checks: the pack's, unless someone chose ours for the slot
  (`PUT …/player/<slot>/available-by`, `{"by":"PACK"}` or `{"by":"OURS"}`). Choosing ours saves no memory.
- **Blocked check:** the session's logic process answers one question at a time, so a lookup holds up its available
  counts: 20 seconds at most (without *show every way* mostly far less), a full one 5 minutes. Each lookup is a line in the tracker's log (`looked up …`).

## Lockageddon

New sessions with locks use the Lockageddon APWorld (`apworlds/lockageddon/`, in the gateway's image). Nobody can
connect as its slot `Lockageddon` (`SlotLocked` even with its password); the same holds for `Locks` in old World Locks
sessions, which run as before.

- **A seed keeps the hash** of the APWorld it was made with (`Lockageddon (bundled with the gateway)`); an image with
  another one is named when the spoiler log or the logic needs the seed again.
- **Handed-out items:** every 3 s the tracker sends `/send_location "Lockageddon" "<location number>"` for each key
  received whose location isn't checked. An item didn't arrive: look at the `Lockageddon` slot's checked locations.
- **An uploaded seed** with a Lockageddon or World Locks slot is refused: locks are made only when generating here.

## Administrators

- **Without single sign-on** there are none, unless `ADMIN_PASSWORD_LOGIN=true`: for local testing and the demo
  (`docker-compose.local.yml` sets it), **never on a public server**. Then, with two-factor login required:

  ```sh
  docker compose exec tracker randogeddon admins --create <person>      # prints the password once
  docker compose exec tracker randogeddon admins --grant <person>       # an existing login; --revoke takes it back
  docker compose exec tracker randogeddon admins --reset-2fa <person>   # lost authenticator and recovery codes
  ```

  `randogeddon help` lists every command (also `logins`, `sessions`, `slots`). `--grant`, `--reset-2fa` and turning
  two-factor on end the account's other logins.
- **Through Authentik** (`OIDC_*`, see `.env.example`): members of `OIDC_ADMIN_GROUP` (default
  `randogeddon-administrators`) are the Administrators, linked by their verified address; only a login through
  Authentik counts, or by the emergency link below, each for a day. In Authentik:
  - an OAuth2/OpenID provider: confidential, redirect `https://<BASE_DOMAIN>/api/login/oidc/callback`, scopes
    `openid email profile`, back-channel logout `https://<BASE_DOMAIN>/api/login/oidc/backchannel`;
  - its application bound to the group, with a second factor required;
  - webhooks `POST /api/login/oidc/updated` and `…/deleted`, both with `OIDC_DELETION_TOKEN` in their header.

  An account goes when Authentik deletes it. Sessions run on while it can't be reached.
  **Emergency link:** `docker compose exec tracker randogeddon admins --login <person>` prints a login link for an
  Administrator (once, 15 minutes); each use is in the tracker's log.

## The live server

A VM behind a host with Traefik (`docker-compose.proxy.yml`). It holds only what runs; the images are built on a PC
(WSL) and come from a registry (login with a read-only token). Its machines, addresses and accounts are written down
outside this repository.

| What | Where |
|---|---|
| `.env` (mode 600), the compose files, `data/`, `minecraft/`, `custom_worlds/` | `/srv/randogeddon/` |
| compose files of the running version and the good one before it | `/srv/randogeddon/releases/<tag>/` |
| the database | the volume `randogeddon_postgres-data` |
| working copies, made anew by the gateway: APWorlds, Archipelago's logs, temporary files | the volumes `randogeddon_gateway-work`, `randogeddon_gateway-tmp` |
| dumps (each update's and a daily one; the APWorlds and packs, and the sessions' files, in their own; 14 days; root only) | `/srv/backups/` |
| the daily dump | `/usr/local/sbin/randogeddon-backup`, `randogeddon-backup.timer` (01:45) |

`scripts/deploy.sh` keeps these in the server's `.env`: `TRACKER_IMAGE`, `GATEWAY_IMAGE`, `MINECRAFT_IMAGE`,
`MODERATOR_IMAGE`;
`IMAGE_TAG` and `GATEWAY_TAG` (the running version, or an `edge` build's commit); `GOOD_IMAGE_TAG` and
`GOOD_GATEWAY_TAG` (the last that passed the check); `PREVIOUS_IMAGE_TAG` and `PREVIOUS_GATEWAY_TAG` (the good one
before). `docker compose` by hand needs `sudo` there.

## Deploying

In WSL, from a committed state:

```sh
./scripts/deploy.sh             # build, audit, push, switch, check; a release's bridge, forge and GitHub release
./scripts/deploy.sh --publish   # build, audit and push only; the server isn't touched
./scripts/deploy.sh --switch    # build nothing: the server to this commit's images as published
./scripts/deploy.sh --rollback  # back to the last good version (code only: a migration that ran needs its dump)
```

- **A release** is the commit of a tag `v<version>`, signed by a key whose fingerprint that commit's `release-signers`
  names (public keys: `gpg --import`). That file decides who can publish: review a change to it like one to the
  deploy. Anything else goes out as `edge`, without signature check and audit.
- **A release needs** its section in `CHANGELOG.md` and the bridge's signing key. The checkout's `.env` isn't read.
- **The audit** (`scripts/audit.sh`) stops a release on a finding in our own dependencies, or when it can't run. An
  accepted finding goes into `osv-scanner.toml` with a reason and a date; `SKIP_AUDIT=1` passes one release. Findings
  in the images' system packages are only reported.
- **The switch:** pull; stop the tracker and the gateway; dump the database; put the compose files and `.env` in
  place; start; check (`/healthz`, the gateway's, the minecraft service's and the moderator's ports, no restart within
  15 seconds). The
  dashboard and the game servers are down from the stop to the start. On a failure it starts the version before again,
  or, once the settings are written, names the last good version for `--rollback`.
- **It refuses**, with nothing changed: a database that doesn't run (start it first), a missing `TRUSTED_PROXIES` or
  `BASE_DOMAIN`, a minecraft folder that is a symbolic link. **It warns** when the newest nightly dump is older than
  36 hours; the panel tells the Administrators too, also when one failed (its table `nightly_dump`).
- **A rollback** uses the kept compose files in `releases/<tag>/`. Missing there (deployed before 0.23.7):
  `git show <tag>:docker-compose.yml` and the same for `docker-compose.proxy.yml`.

**Once on the PC**, in `~/.config/randogeddon/`:

| What | |
|---|---|
| `deploy.env` (mode 600) | `IMAGES` (the registry's path), `BRIDGE_REGISTRY` and `FORGE_URL` (`https://` only), `FORGE_REPOSITORY` (`owner/name`), `DISCORD_…` (below) |
| `bridge-publish.token` (mode 600) | the token that may write the bridge's builds |
| `forge-release.token` (mode 600) | a forge token that may write the repository's releases |
| `bridge-signing-key` | signs the bridge's checksums; without a passphrase, the key of `bridge/signing-key.pub` |

**Keep a copy of the signing key**: a new one means a new `bridge/signing-key.pub` and a new fingerprint in the README
and the web app. Also needed: `docker login` with a token that may push, the SSH alias `randogeddon-live` (or
`DEPLOY_SSH`), `ssh-keygen`, and `gh` logged in for a release. To check a built bridge's signature:
`scripts/publish-bridge.sh <version> <image> --check`.

**The changelog in Discord:** make two posts by hand in the forum channel (English, German) and a webhook of that
channel. Into `deploy.env`: `DISCORD_CHANGELOG_WEBHOOK` (a secret: whoever has it can write there),
`DISCORD_CHANGELOG_POST_EN` and `DISCORD_CHANGELOG_POST_DE` (the last number of each post's link). Without the webhook
nothing is posted, without a post's ID that language is left out.

After a full deploy or `--switch` to a release, `deploy.sh` posts from `.docs/discord/CHANGELOG.en.md` and
`.docs/discord/CHANGELOG.de.md` every version not posted yet, oldest first. A failing post fails nothing. By hand:

```sh
./scripts/discord-changelog.sh --live <version>    # what is left up to <version>; also: en or de alone, --dry-run
./scripts/discord-changelog.sh <version>           # this version alone, whatever was posted before
```

What was posted last is in `~/.config/randogeddon/discord-posted` (`DISCORD_CHANGELOG_STATE`; lines like
`de=0.24.18`); without it `--live` posts only `<version>`.

**Restoring a dump:**

```sh
cd /srv/randogeddon
gzip -t /srv/backups/<dump>.sql.gz          # a damaged file stops here
zcat /srv/backups/<dump>.sql.gz | tail -1   # the two dumps that belong to it
docker compose stop tracker gateway
docker compose exec -T postgres psql -X -U randogeddon -d postgres -v ON_ERROR_STOP=1 \
  -c 'DROP DATABASE randogeddon' -c 'CREATE DATABASE randogeddon OWNER randogeddon'
docker compose run --rm database-roles      # the roles the dump's policy names
gunzip -c /srv/backups/<dump>.sql.gz | docker compose exec -T postgres \
  psql -X -U randogeddon -d randogeddon -v ON_ERROR_STOP=1 --single-transaction
for own in library-<state> sessions-<state>; do
  gunzip -c "/srv/backups/randogeddon-$own.sql.gz" | docker compose exec -T postgres \
    psql -X -U randogeddon -d randogeddon -v ON_ERROR_STOP=1 --single-transaction
done
docker compose up -d                        # makes the owners and rights again
```

- It stops at the first error and leaves the database empty, never half restored.
- `GATEWAY_DB_USER` must be the name the dump was made with (a policy names it). A dump from before 0.23.4 also needs
  the roles that own its tables.
- **The two dumps beside it:** `randogeddon-library-…` has the uploaded APWorlds and tracker packs,
  `randogeddon-sessions-…` the sessions' files and saves. Each is made only when something in it changed; its date is
  its last use. An older dump doesn't name them: before 0.27.9 the sessions' files are in the dump itself (leave that
  one out), and the library is the newest one, or none before 0.27.5. Without them the gateway takes over what `data/`
  still has.
- **Not in a dump, back them up too:** `TOTP_KEY`, `custom_worlds/` and `minecraft/`.
- **`data/` is made from the database:** at its start the gateway puts back what is missing or differs in
  `data/sessions/` (of a save the newer one counts), `data/apworlds/` and `data/trackerpacks/`, and gives the tracker
  the prepared packs, which are in no dump.
- **A save that can't be read:** the game server doesn't start and its log says so. Delete `AP_<seed>.apsave` in
  `data/sessions/<id>/` and start it: it goes on with the database's, at most 5 minutes older. To go back to a restored
  dump's save, delete the folder's the same way.
- On a new server: `docker compose up -d postgres` first, then from `run --rm database-roles` on.

## Avatars

In the database (`avatars`, 256-pixel WebP, mostly 5 KB, 30 at most; `avatar_blocks`: who may not upload), so in every dump until
that is deleted (14 days). An account's go when it is deleted.

## Game icons

They are in the database (table `game_icons`), so in every dump. From before 0.27.1, start 0.27.5 once first:
it takes those of `data/gameicons` over; the folder isn't used after that.

## Updating Archipelago

A session runs only with the release it was generated with (`/opt/archipelago/<version>` in the gateway's image):
so the old one stays in the image, in `AP_OLDER`, until its last session is gone. Each release takes about 330 MiB of
memory (its two preloaded Pythons).

1. The defaults of `AP_VERSION` (the new tag), `AP_COMMIT` (its commit) and `AP_OLDER` (`<version>@<commit>` of each
   older release, space between) in `docker-compose.yml`, which is all a deploy takes, and in the `Dockerfile`
   (`git ls-remote https://github.com/ArchipelagoMW/Archipelago refs/tags/<version>`; the build checks it).
2. Make its lock, or the build stops: in a `python:3.12-slim` container with the build stage's packages, install the
   old lock's pip, setuptools and Cython, run the release's `python ModuleUpdate.py -y`, take `pip freeze --all`. An
   older release's lock stays as long as it is in `AP_OLDER`.
   - `archipelago/requirements-<version>.lock`: each `name==version`, at Archipelago's own pin where it has one, with
     the sha256 of every file PyPI has for it (`https://pypi.org/pypi/<name>/<version>/json`)
   - `….git.txt`: lines with a git address, unchanged; each must end in its commit
   - `….newer.lock`: what is kept newer on purpose (certifi), with hashes too
3. `docker compose build` (it checks that Archipelago's updater finds nothing to install), then recreate the gateway.
4. The new release starts with an empty APWorld library; try the old one's with *From other releases*.
