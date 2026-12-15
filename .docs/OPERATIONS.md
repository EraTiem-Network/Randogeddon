# Randogeddon: running the server

Setting up, deploying and updating a server, as a compact reference. The README has the overview.

## Building

```sh
git clone <this repo> /srv/randogeddon && cd /srv/randogeddon
cp .env.example .env     # the comments in it say what each setting is
docker compose build     # BuildKit (docker buildx); the native images need about 8 GB of RAM
```

- Gradle's libraries come from Maven Central, the Gradle plugin portal and Google, or a mirror of them
  (`RANDOGEDDON_MAVEN`; its login from your Gradle init script, found by URL or by `RANDOGEDDON_MAVEN_NAME`). The
  init script is passed into the build as a secret (`GRADLE_INIT_SCRIPT`, default `~/.gradle/init.gradle.kts`),
  never into an image; `BUILDX_BAKE_ENTITLEMENTS_FS=0` spares the build's question for it.
- Too little memory on the server: build elsewhere, then
  `docker save randogeddon-tracker:latest randogeddon-gateway:0.6.8 randogeddon-minecraft:latest | ssh you@server docker load`
  (the gateway's tag is the Archipelago release).
- Without a Maven mirror: `GRADLE_INIT_SCRIPT=/dev/null` (the file the setting names must exist).
- Before the first start: `install -d -o 1000 -g 1000 data minecraft` (the gateway's and the minecraft service's
  folders, both uid 1000's; Docker would make them root's).
- **What a build takes is pinned by content:** the base images, the Dockerfile's frontend, mailpit and the audit's
  scanner by digest (`name:tag@sha256:…` where they are written), but for two that follow their moving labels on
  purpose (the user, 2026-12-15: `postgres:18-alpine`, `eclipse-temurin:17-jre-alpine`; pinned again if one ever
  breaks something); Archipelago's Python packages by
  `archipelago/requirements-<AP_VERSION>.lock` (hashes; `.git.txt`: the two packages that only come from a git
  repository, by commit; `.newer.lock`: what is kept newer than Archipelago's own pin, the CA bundle); Gradle's
  libraries and plugins by `gradle/verification-metadata.xml`, its wrapper by `distributionSha256Sum`; the web
  build's npm tooling by `kotlin-js-store/`; the new web app's npm packages by `web/package-lock.json` (each with its
  hash; `npm ci`). A build stops when one of them doesn't fit.
  `./scripts/base-images.sh` says which pinned image has a newer digest under its tag (exit 1); to raise one,
  change its digest where it is written, build, run the audit and the demo.
- **The tracker's image serves two web apps:** the old one (Compose, `/app/web`) at `/`, and the new one (SvelteKit,
  `/app/web-next`, `WEB_NEXT_DIR`) at `/next/` beside it while it is built page by page (from 0.25.3: its
  foundation, a page of its parts at `/next/#/kit`); nothing links there yet, and every link (mails, single sign-on,
  the command line's) still opens the old one. `/next/` has its own content policy (the old one's without
  WebAssembly, its start script allowed by hash, see DEVELOPMENT.md); its `_app/immutable/` files are kept a year,
  the rest is revalidated, all of it precompressed (Brotli, gzip) as the old app's. `docker-compose.web.yml` (the
  demo on published images) mounts only the old app; `/next/` is the image's.

## Traefik and DNS

- **DNS:** `randogeddon.eratiem.net` and `*.randogeddon.eratiem.net` pointing at the server; a new session needs no
  change anywhere.
- **The wildcard certificate** needs the DNS challenge: a second cert resolver (`TRAEFIK_DNS_CERTRESOLVER`, default
  `letsencrypt-dns`), e.g. `dnsChallenge: {provider: cloudns}`. In ClouDNS a sub-user for this zone only (*API
  Sub-Users*: a password of letters and digits, *Read and write*, limits 0 but one zone; the server's IPv4 **and**
  IPv6 allowed; the zone delegated to it); `CLOUDNS_SUB_AUTH_ID` and `CLOUDNS_AUTH_PASSWORD` in Traefik's environment
  (e.g. a systemd drop-in with `EnvironmentFile=`, mode 600).
- **With Traefik's labels:** `COMPOSE_FILE=docker-compose.yml:docker-compose.traefik.yml`; check `TRAEFIK_NETWORK`,
  `TRAEFIK_ENTRYPOINT`, `TRAEFIK_CERTRESOLVER`, `TRAEFIK_DNS_CERTRESOLVER`.
- **A second port for web pages, 38281:** a tracker or client that is a web page (built on archipelago.js) can't
  reach port 443: a browser's URL drops the default port of `wss://`, and the library then fills in Archipelago's
  own, 38281. So the game servers' router also listens there, with the same certificate: an entry point in
  Traefik's static configuration (`archipelago: {address: ":38281"}`, with `websecure`'s timeouts), the port open
  in the firewall, and the entry point on the router (`TRAEFIK_AP_ENTRYPOINTS=websecure,archipelago`, or in the
  file below). Such a page then takes `<session-id>.randogeddon.eratiem.net` without a port. Everything else
  stays on 443, which the dashboard keeps showing.
- **With the file provider** (Traefik on a host, Randogeddon in a VM): `docker-compose.proxy.yml` publishes 38281 and
  8000; the routers:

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

- **Database logins:** each program always has a role of its own, never the superuser's: the tracker's owns the
  tables and has twelve connections at most, the gateway's has only what the gateway needs (Archipelago's Python
  runs beside it) and six. Neither may make temporary tables (taken from everyone but the superuser). The one-off `database-roles` makes both before each start, the tracker gives the gateway's its login and
  rights. `TRACKER_DB_USER` / `TRACKER_DB_PASSWORD` and `GATEWAY_DB_USER` / `GATEWAY_DB_PASSWORD` name them
  (`openssl rand -hex 32` each; printable characters); unset, the names are `randogeddon_tracker` and
  `randogeddon_gateway` and the passwords are derived (the tracker's from `POSTGRES_PASSWORD`, the gateway's from
  `INTERNAL_TOKEN`). A name that is the superuser's, or the same for both, is refused: the tracker doesn't start
  then (`docker compose logs database-roles`). A gateway role renamed by hand leaves the old one behind
  (`DROP OWNED BY <old>; DROP ROLE <old>`).
- **The browser's side:** over HTTPS the login cookie is `__Host-randogeddon_session` (the plain name on a plain
  `http://` test instance; a browser that still sends the plain one over HTTPS has that login ended on the
  server); a change asked for by another site's page is refused (403 `OTHER_SITE`: the `Origin` or
  `Sec-Fetch-Site` header says so; the command line, the bridge and scripts send neither). The page may use full
  screen and write the clipboard, nothing else (`Permissions-Policy`); its content policy loads only from itself.
- **The database's reach:** on a network of its own that only the tracker, the gateway and `database-roles` join
  (the minecraft service doesn't); its superuser logs in only inside its own container
  (`docker compose exec postgres psql -U randogeddon`). A statement ends after 20 s and a wait for a lock after 5 s
  (not for a migration); the programs' logs are in UTC.
- **`TRUSTED_PROXIES`** (addresses or CIDR ranges, comma-separated): only these peers' `X-Forwarded-For` is believed,
  by the tracker (the rate limits, the streams' counts) and the gateway (the waiting connections per address). Unset:
  every peer's. With `docker-compose.proxy.yml` and `docker-compose.traefik.yml` it is required, as `BASE_DOMAIN`
  is: compose refuses every command without them (the proxy overlay: the address Traefik's host reaches the VM
  from; the Traefik overlay: Traefik's address on its network).
- **`PUBLISH_ADDRESS`** (the proxy overlay; default `0.0.0.0`, IPv4 only): the address the two ports are published
  on, best the VM's own on the network Traefik comes from. `docker-compose.local.yml` publishes on `127.0.0.1` only
  (local testing, with a mail catcher that has no login: never on a reachable server).
- **`POSTGRES_MEMORY`** (default `1g`): the database's memory limit; it also has a limit on processes and only the
  capabilities its start needs. The tracker's own file system is read-only (it writes its state volume).
- **Mail:** `MAIL_HOST`, `MAIL_USER`, `MAIL_PASSWORD`, `MAIL_FROM` (`MAIL_ADDRESS`: an internal address for a server
  whose public one leads back to this host). Without `MAIL_HOST` mails only go to the tracker's log (whole, with their
  links: for local testing); with it, the log names a mail's account, never its address.
- **`TOTP_KEY`** (`openssl rand -base64 32`) encrypts the two-factor secrets: keep it with the backups. The made-up
  hidden addresses of the forgotten-password page are derived with it too (another key: other made-up addresses).
  That page is only offered with `MAIL_HOST` set.
- **Hosted Minecraft:** `MINECRAFT_EULA=true` accepts Mojang's EULA for every hosted server, and `MINECRAFT_TOKEN`
  (`openssl rand -hex 32`, not the internal one) is what the gateway calls the minecraft service with (nothing runs
  without both; the deploy sets a token if there is none); `MINECRAFT_SERVERS` at once, `MINECRAFT_MEMORY` for all of
  them together. The service mounts only `minecraft/` beside `data/` (owned by uid 1000; out of `data/` since
  0.23.7, which the gateway's user could change: the deploy moves an existing `data/minecraft/` there once).
- **PopTracker (the tracker packs' own logic):** the gateway's image has a pinned PopTracker release
  (`/opt/poptracker/`, GPL-3.0-only, its source in `/opt/poptracker/source/`), set by the image's `POPTRACKER`; empty
  turns it off. It runs as Archipelago's user without a screen, only while that session's game server runs: it never
  starts or wakes one, and ends with it (sleep, stop, crash). Since 0.24.9 one runs for every slot whose game has a
  tracker pack in use and that has checks left, as long as the game server is awake (the tracker asks for each about
  every 3 seconds: the dashboard's available checks and the slot panel's list come from it), and for a slot whose game
  map is open. Each takes 140 to 190 MB and about 5 % of one core at 4 frames a second (measured on a real server on
  2026-12-03; an earlier test gave 84 to 505 MB by pack, the more the larger the pack's images): plan the gateway's
  memory limit (`GATEWAY_MEMORY`) with `POPTRACKERS_AT_ONCE` of them besides the game servers and the generations.
  `POPTRACKERS_AT_ONCE` at most (8). The tracker's own questions take only a free place, and start none while two are
  still starting (a game server woken by a player doesn't start them all in the same second); a slot beyond the limit
  keeps Randogeddon's own logic on the dashboard. A map opened for a slot without one takes the place of one no
  map asked for in the last half minute (one only the tracker asks for first); if every one had its map open that
  lately, the map says it's busy. Each ends `POPTRACKER_IDLE_MINUTES` after the last question for its slot (10), at
  `POPTRACKER_FPS` frames a second (4). One that ends by itself or doesn't connect and report within a minute is tried
  again a minute later at the earliest, said in the gateway's log. `data/poptracker/` holds their homes (`homes/`) and the packs' copies they run on (`packs/`, one per
  pack, variant and reader version), both made anew at each start of the gateway.
- **The packs' item grids (since 0.24.11):** when the gateway prepares a tracker pack (at its upload, when its game or
  variant changes, and once for each pack at the first start of a gateway with a newer reader), it also reads the
  pack's items and item layouts and has Archipelago's Python put the item images on image sheets
  (`pack_sprites.py` beside `list_games.py` in each Archipelago home; Pillow from Archipelago's own locked
  requirements; as Archipelago's user, two minutes at most, a few seconds on the packs tried). The sheets lie in
  `data/trackerpacks/<id>/items/` (PNG, 2048 pixels a side at most, eight at most). Without an Archipelago release in
  the gateway, or when the script fails, a pack keeps its item grid without pictures and its row in the pack list says
  so. The items' states come from the same PopTracker as the logic (about one more line of output a second, no further
  process); the last ones known are kept in the session's kept state and in a finished session's archive.
- **Which logic counts a slot's available checks (since 0.24.12):** where a slot has both the session's logic and
  its pack's, the pack's counts until someone chooses otherwise for that slot (`PUT …/player/{slot}/available-by`
  with `{"by":"PACK"}` or `{"by":"OURS"}`: the players of the slot, the session's Session-Managers, Administrators;
  not on share links, not in a finished session). The choice is the slot's, for everyone who sees it, and is kept
  with the session's kept state (no schema change; a state kept by an older tracker reads as the pack's). With ours
  in use the slot's PopTracker runs on as before and its count is still kept, so nothing is saved by choosing ours:
  it only changes which number is shown. The Map tab's views don't follow it (each view says which logic it shows).
- **What blocks a check (since 0.24.13):** the lookup in the Session-Management panel (Administrators,
  Session-Managers, support) is one question to the session's logic process (`logic_run.py`, `"blocked"`), through the
  gateway (`POST /internal/sessions/{id}/logic/blocked`). It works on copies of the slots' states and changes nothing,
  but the process answers one question at a time: a lookup holds the session's usual logic questions (the available
  counts, the maps) until it is answered, 20 seconds at the most (then what wasn't worked out says "took too long").
  It follows a chain 8 checks deep, with at most 6 items a check and 6 places an item. Each lookup is a line in the
  tracker's log (`looked up what blocks`, who, the session, the slot, the check); nothing goes to the feed or the
  database. No logic running (the game server asleep): the panel says so and asks nothing.
  Since 0.24.14 the same can be asked from an item (`"blocked_item"`,
  `POST /internal/sessions/{id}/logic/blocked-item`): where the copies of a slot's item still to come lie, each
  check followed with the same limits (the item counts as the top of the chain, its checks are one deep), logged by
  the logic as "Where an item of slot N lies" and by the tracker as `looked up where <item> of slot N lies`; the list
  of a slot's item names (`.../manage/blocked/items`) asks the logic nothing and isn't logged.
- **PopTracker's way to the game servers:** each PopTracker connects to the gateway only, on `127.0.0.1` inside the
  gateway's container (`POPTRACKER_PORT`; 0, the default: a free port at each start; never published, and a
  connection from anywhere else is closed), with a key made for its run in the address (one connection, forgotten
  when the run ends). The gateway connects on to the slot's game server as a tracker (`Tracker`, `NoText`), with the
  room's password, which PopTracker never sees: no slot's password is on any command line. Only what a tracker reads
  passes; a pack's checks, chat, data storage writes, bounces and status updates are dropped (`PopTracker for <session>/<slot>:
  <kind> not passed on`, once per kind and connection). It counts as no player and adds nothing to the feed.
- **Randogeddon's own connections to a game server (since 0.24.14):** the tracker's per slot, the gateway's listener
  and room capture and each PopTracker's reach MultiServer on the WebSocket path `/randogeddon-own`
  (`OWN_CONNECTION_PATH` in `shared/.../GameServer.kt` and `OWN_PATH` in `archipelago/serve.py`: the two must stay
  the same). `serve.py` leaves out MultiServer's Join, Part and TagsChanged texts for those connections; the game
  server's log still has each one, as `Notice (all), not sent (a connection of Randogeddon's own): ...`. The relay
  connects players without a path, so they are announced as ever; a connection whose path can't be read is announced
  too.
- **A PopTracker that fails (since 0.24.14):** `docker compose logs gateway | grep 'PopTracker for <session>/<slot>'`
  shows `... failed (failure N in a row): <why>; tried again in S s at the earliest`, then `... wrote L lines (C
  characters): a RG-STATE, b RG-ITEMS, c RG-TAB, d others; the last k of those others:` and one `... wrote: <line>`
  each (cut at 300 characters; the run's key shows as `***`). The reasons: "its connection ended (Ping timeout)" (it
  didn't answer the gateway's ping for 2 minutes), "it closed its connection", "the game server closed the
  connection", "no report since it connected", "no report for N s" (it reported, then wrote no state for 2 minutes),
  "it ended by itself (exit code X)", "it didn't start", "it asked a question on its console (nobody answers
  there)" (since 0.24.15: ended at that line; the last lines hold the question). A large count of others, or of
  `RG-ITEMS`, is a run that floods its output. The slot's next run waits 1, 2, 4, 8, 16, then 30 minutes; the count starts anew after a run
  that worked for 10 minutes, with another pack or variant, or after an hour without a failure. No warning: the
  gateway ended the run itself (nobody asked for it for a while, the game server sleeps, room for another slot's, a
  new pack).
- **PopTracker and the internet (since 0.24.15):** PopTracker asks the internet for its community pack list and
  each pack's updates at every start, which can't be turned off, and asks on its console where it finds an update
  (or where a pack's own update address is on a host it doesn't trust): a question nobody answers, asked again
  without end (seen on the running session with 0.24.14: 80.5 million lines in two minutes). So its processes are
  started with `SSL_CERT_FILE` and `SSL_CERT_DIR` naming a path that doesn't exist (`/nonexistent`): no HTTPS
  request gets through (`HTTP: SSL handshake failed` and `Nowhere to check for updates of <pack>` in its output,
  which is as it should be), and its one connection, to the gateway on `127.0.0.1`, needs none. The copy it runs on
  (`data/poptracker/packs/<pack>~<variant>~r<reader>~c<copy>`) has no `versions_url`. A newer version of a pack is
  never fetched by itself: upload it in the admin panel.
- **The gateway's two users:** the gateway is uid 1000 and owns `data/`; Archipelago's processes (the game servers,
  generations, APWorld code) are uid 1100 and get only the session folders, which the gateway gives to group 1100
  at each start (the host needs no group of that number). Its container starts as root with `cap_add: [SETUID,
  SETGID, KILL]` and nothing else, and `init: true`; it is limited by `GATEWAY_MEMORY` (5 GB), and out of memory the
  kernel ends a generation or a game server before the gateway. `docker compose exec gateway …` is root now:
  `-u randogeddon` or `-u archipelago` for one of the two. Before going back to a version before 0.23.2.1:
  `chown -R 1000:1000 data/`.

## Lockageddon

New sessions with locks are made with the Lockageddon APWorld (`apworlds/lockageddon/`, which the gateway image brings
beside World Locks as it copies all of `apworlds/`). Its slot is called `Lockageddon`; nobody plays it, and nobody can
connect as it: the tracker keeps it locked at the gateway (`SlotLocked` even with its password, which only
`randogeddon slots` lists), World Locks' `Locks` of an older session too, from the tracker's first look after a start.

- **Seeds keep what they were made with.** A seed's state keeps the bundled Lockageddon's hash
  (`Lockageddon (bundled with the gateway)`), or World Locks' for a session made before; a later image that changes the
  bundled APWorld is named when the spoiler log or the logic needs the seed again.
- **Handed-out items** are the tracker's work, every 3 s: it has the gateway write `/send_location "Lockageddon"
  "<location number>"` to the game server's console for each key the slot has received whose location the room doesn't
  show checked. The command is kept as a `handout` event of the session (and in its baseline), so a tracker restart
  doesn't send it again; a game server that started again meanwhile gets it again if it isn't shown checked. Nothing to
  configure; if an item doesn't reach its player, the room's checked locations of the `Lockageddon` slot say whether the
  server took it.
- **An uploaded seed** with a Lockageddon (or World Locks) slot is refused: its locks are made when a seed is generated
  here.
- **Old sessions** with World Locks run as before: its APWorld stays in the image, unchanged.

## Administrators

- **Without single sign-on** nobody is an Administrator, unless `ADMIN_PASSWORD_LOGIN=true` is set: for local
  testing and the demo (`docker-compose.local.yml` sets it), never for a public server. With it:
  `docker compose exec tracker randogeddon admins --create <person>` (prints the password once), `--grant` /
  `--revoke` for an existing login; their login needs two-factor. Without it those commands refuse (`--revoke`
  works). Granting the flag, resetting two-factor (`--reset-2fa`) or an Administrator turning two-factor on ends
  the account's other logins. Since 0.23.1: a server that ran without single sign-on has no Administrators after
  the update until the setting is set.
- **Through Authentik** (`OIDC_*`): members of `OIDC_ADMIN_GROUP` (default `randogeddon-administrators`) are the
  Administrators, linked by their verified address, with Authentik's MFA instead of the app's; their login lasts a day
  and only such a login reads as an Administrator (no password or CLI login for them). In Authentik:
  - an OAuth2/OpenID provider: confidential, redirect `https://<BASE_DOMAIN>/api/login/oidc/callback`, scopes
    `openid email profile`, back-channel logout `https://<BASE_DOMAIN>/api/login/oidc/backchannel`;
  - its application bound to the group, with a second factor required;
  - webhooks `POST /api/login/oidc/updated` and `…/deleted`, both with `OIDC_DELETION_TOKEN` in their header.

  Authentik holds their name, address and password (*Your account* links there); their accounts go when Authentik
  deletes them. While Authentik can't be reached nobody administrates; the sessions run on.

## The live server

The live Randogeddon runs in a VM behind a host with Traefik (`docker-compose.proxy.yml`). It holds only what runs;
the images are built on a PC (WSL) and come from a registry. Its machines, addresses and accounts are written down
outside this repository.

| What | Where |
|---|---|
| `.env` (mode 600), `docker-compose.yml`, `docker-compose.proxy.yml`, `data/`, `minecraft/`, `custom_worlds/` | `/srv/randogeddon/` |
| each kept version's compose files (the running one's and the good one before it) | `/srv/randogeddon/releases/<tag>/` |
| the database | the volume `randogeddon_postgres-data` (the TOTP key file without `TOTP_KEY`: `randogeddon_tracker-state`) |
| dumps (each update's, a daily one; 14 days; root only) | `/srv/backups/` |
| the daily dump | `/usr/local/sbin/randogeddon-backup`, `randogeddon-backup.timer` (01:45) |

`scripts/deploy.sh` keeps the image settings in its `.env`: `TRACKER_IMAGE`, `GATEWAY_IMAGE`, `MINECRAFT_IMAGE`,
`IMAGE_TAG` and `GATEWAY_TAG` (the running version; for an `edge` build the commit), `GOOD_IMAGE_TAG` and
`GOOD_GATEWAY_TAG` (the last version that passed the switch's check), `PREVIOUS_IMAGE_TAG` and
`PREVIOUS_GATEWAY_TAG` (the good one before that); `GRADLE_INIT_SCRIPT=/dev/null`. The server is logged in to the
registry with a read-only token. With `.env` at mode 600, `docker compose` by hand there needs `sudo`.

## Deploying

In WSL, from a committed state. A release only from its tag `v<version>`, signed by a key whose fingerprint the
tagged commit's `release-signers` names (the signers' public keys in the machine's keyring: `gpg --import`; a
change to that file decides who can publish and is reviewed like a change to the deploy), anything else as `edge`,
unchecked:

```sh
./scripts/deploy.sh             # build, audit, push, switch, check; a release's bridge and GitHub release
./scripts/deploy.sh --publish   # build, audit and push only; the server isn't touched
./scripts/deploy.sh --switch    # build nothing: the server to this commit's images as published
./scripts/deploy.sh --rollback  # back to the last good version (code only: a migration that ran needs its dump)
```

- **A release is built** from the checkout alone (its `.env` isn't read; `NATIVE_MARCH` and `NATIVE_OPTIMIZATION`
  must be unset), from a Gradle cache only releases write, and needs its section in `CHANGELOG.md`. Then
  `scripts/audit.sh` looks at what was just built: a finding in the project's own dependencies (Go, JVM and
  Kotlin, Python) stops the release before anything is pushed, as does an audit that couldn't run. A finding that
  is known and accepted goes into `osv-scanner.toml` with its reason and a date; `SKIP_AUDIT=1` passes one release.
  The images' operating system packages are reported (a line each, the full lists in the folder the audit names)
  and stop nothing: they are the base images', and `scripts/base-images.sh` says when newer ones exist.
- **The switch on the server**, in this order: the images pulled; the tracker and the gateway stopped; the
  database dumped; the version's compose files and `.env` put in place; started; checked (the tracker's `/healthz`,
  the gateway's and the minecraft service's ports, neither starting again within 15 seconds). The dashboard and
  the game servers are down for the dump's seconds and the start. A failure before the settings are written
  starts the version before again and says so; after it, the message names the last good version.
  It refuses, with nothing changed: a database that is there but doesn't run (start it first), a missing
  `TRUSTED_PROXIES` or `BASE_DOMAIN`, a minecraft folder that is a symbolic link. It says how old the newest
  nightly dump is, and warns above 36 hours (nothing else tells when the nightly dump fails).
- **A rollback** goes to the last version that passed the check, or from that one to the good one before it, each
  with its own compose files (kept in `releases/<tag>/`; a version deployed before 0.23.7 has none and is refused
  until its two files are put there: `git show <tag>:docker-compose.yml`). The minecraft folder goes back to where
  that version mounts it.

Needed once on the PC: `~/.config/randogeddon/deploy.env` with `IMAGES` (the registry's path), `RANDOGEDDON_MAVEN` and
`BRIDGE_REGISTRY`; `docker login` with a token that may push; an SSH alias (`DEPLOY_SSH`, default `randogeddon-live`);
for the bridge, `~/.config/randogeddon/bridge-publish.token` (mode 0600) and the signing key
`~/.config/randogeddon/bridge-signing-key` (without a passphrase, the key of `bridge/signing-key.pub`; keep a copy:
a new key means a new `bridge/signing-key.pub` and a new fingerprint in the README and the web app). A release stops
before it builds without that key, and before it pushes unless the built bridge's checksums are signed with it
(`scripts/publish-bridge.sh <version> <image> --check`; `ssh-keygen` needed); only a build that isn't a release may
stay unsigned. `BRIDGE_REGISTRY` must be `https://`; `gh` logged in for every release. The server keeps the
running and the good version before it (images and compose files), WSL only what was just pushed.

For the changelog in Discord (since 0.24.18), once: in the Discord forum channel make two posts, one for the English
and one for the German changelog, and a webhook of that channel (channel settings, Integrations). Into
`~/.config/randogeddon/deploy.env` (mode 0600; the webhook's address lets anyone who has it write there):
`DISCORD_CHANGELOG_WEBHOOK` (the webhook's address), `DISCORD_CHANGELOG_POST_EN` and `DISCORD_CHANGELOG_POST_DE`
(each post's ID: the last number of the post's link). Discord is told when live is updated (since 0.24.19; 0.24.18
posted when a version was published): once the server runs a release and passed the switch's check (a full deploy
and `--switch`; never `--publish`, `--rollback` or an edge commit), `deploy.sh` posts the sections of
`discord/CHANGELOG.en.md` and `discord/CHANGELOG.de.md` into them: for each language every version up to the one
live now runs that wasn't posted there yet, oldest first, a message each (live may skip versions). What was posted
last is kept a language in `~/.config/randogeddon/discord-posted` (`DISCORD_CHANGELOG_STATE`; lines like
`de=0.24.18`); without it only the version switched to is posted. It never makes a post of its own. Without the
webhook nothing is posted; a language without its post's ID is left out. A failing post fails nothing (the server
runs the version): it is sent again with `./scripts/discord-changelog.sh --live <version>` (with `en` or `de` for
one alone; `--dry-run` shows what would go out). `./scripts/discord-changelog.sh <version>` posts one version's
section whatever was posted before.

**Restoring a dump:**

```sh
cd /srv/randogeddon
gzip -t /srv/backups/<dump>.sql.gz          # a damaged file stops here
docker compose stop tracker gateway
docker compose exec -T postgres psql -X -U randogeddon -d postgres -v ON_ERROR_STOP=1 \
  -c 'DROP DATABASE randogeddon' -c 'CREATE DATABASE randogeddon OWNER randogeddon'
docker compose run --rm database-roles      # the roles the dump's policy names
gunzip -c /srv/backups/<dump>.sql.gz | docker compose exec -T postgres \
  psql -X -U randogeddon -d randogeddon -v ON_ERROR_STOP=1 --single-transaction
docker compose up -d                        # the tables to the tracker's role, the gateway's rights made again
```

It stops at the first error and then leaves the database empty: nothing is restored by half. A dump is whole or not
there (written under `.part`, renamed once `pg_dump` finished and its last line is in it; a switch stops before it
changes anything if its dump fails). Dumps hold no owners or rights (made at every start); they name the gateway's
role in a policy, so `GATEWAY_DB_USER` must be the server's. A dump from before 0.23.4 carries owners and rights
and restores this way only where those roles exist. What a dump doesn't hold: `TOTP_KEY` or the key file in the
tracker's state volume (without it the two-factor secrets are lost), and `data/` (seeds, saves, the uploaded APWorlds,
tracker packs and game icons in `data/gameicons/`). On a new server:
`docker compose up -d postgres` first, then from `run --rm database-roles` on.

## Game icons

The admin panel's *Game icons* need the tracker and the gateway of the same version, both from the release after 0.24.6 on (up to 0.24.6
both native images lacked the icons' types, and the section answered a bare HTTP 500): deploy both images, never only
the tracker. Then check:

- The gateway's log at its start: `Game icons in /data/gameicons (randogeddon rwxr-x---): <n> icons`. In its place an
  error names what is wrong (the folder can't be made, read or written) with its owner and rights. The gateway makes
  a missing `data/gameicons/` itself, as its user (uid 1000, the data folder's owner), mode `rwxr-x---`; the tracker
  reads it through its read-only `/data` as the same uid. By hand, on the server:
  `ls -ldn data/gameicons` shows uid 1000 and `drwxr-x---`; else `sudo chown -R 1000 data/gameicons && sudo chmod 750 data/gameicons`.
- The section in the panel: with no icons it lists the games without one, and no red line. A red line says why:
  *the gateway (<version>) doesn't have this yet: it is older than the tracker (<version>)*: the gateway's image
  wasn't deployed (`docker compose images gateway tracker` shows both tags); *the gateway can't be reached*; *the
  game icons failed*: its cause below it, and in the tracker's log (`docker compose logs tracker | grep -i "game icon"`)
  and the gateway's, each with its stack trace.
- An upload and a removal, and both again after `docker compose restart gateway tracker`.

## Updating Archipelago

A session runs only with the release it was generated with (`/opt/archipelago/<version>` in the gateway image). To
update: `AP_VERSION` to the new tag and `AP_COMMIT` to its commit
(`git ls-remote https://github.com/ArchipelagoMW/Archipelago refs/tags/<version>`; the build checks it), `docker
compose build`, then recreate the gateway once no session of the old release runs. The new release starts with an
empty APWorld library; the old one's can be tried with it (*From other releases*).

The new release needs its lock, `archipelago/requirements-<version>.lock`, or the build stops: build the
`archipelago-build` stage once with Archipelago's own updater installing (as the Dockerfile did before 0.23.7:
`python ModuleUpdate.py -y` in place of the lock's `pip install`), take `pip freeze --all` from it, and write each
`name==version` line with the sha256 of every file PyPI has for it (`https://pypi.org/pypi/<name>/<version>/json`),
at Archipelago's own pin where it has one. Lines with a git address go unchanged into `…<version>.git.txt` (each
must end in its commit), what is kept newer on purpose (certifi) into `…<version>.newer.lock`. The build then
checks that Archipelago's updater finds nothing to install.
