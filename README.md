# Randogeddon

<img src="logo/mark.svg" alt="Randogeddon's mark: a die falling like a meteor" width="120" align="right">

Our self-hosted [Archipelago](https://archipelago.gg) multiworld server (plain `MultiServer`, AP **0.6.8**) with a live
dashboard. Several sessions run at once, each with its own game server at `<session-id>.randogeddon.eratiem.net:443`
and a generated password per slot. Every user creates sessions and manages them in the dashboard's panel; support
helps the players, watchers follow along. Everything runs in Docker behind Traefik; the dashboard is at
`randogeddon.eratiem.net` and needs a login.

A **player** is a person with a login; a **slot** is one YAML, one game of the multiworld, played by one or more
players (Archipelago says "player" for a slot, e.g. in `/send <player>`).

The details: [what it does](.docs/FEATURES.md), [running the server](.docs/OPERATIONS.md),
[development](.docs/DEVELOPMENT.md). What's done and what comes next: [.docs/TODO.md](.docs/TODO.md); every version:
[CHANGELOG.md](CHANGELOG.md).

```mermaid
flowchart TB
  subgraph pc ["a player's PC"]
    clients["game clients that do TLS"]
    plain["game client without TLS, or Minecraft"] -- "localhost:#lt;port#gt;" --> bridge["Randogeddon Bridge"]
    browser
  end
  clients -- "wss://#lt;session-id#gt;.randogeddon.eratiem.net:443" --> traefik
  bridge -- "wss:// (fills in the slot's password)" --> traefik
  browser -- "https://randogeddon.eratiem.net" --> traefik
  traefik[Traefik] --> gateway
  traefik --> tracker
  subgraph gateway ["gateway: checks each Connect's slot password"]
    multiserver["MultiServer per running session"]
  end
  tracker["tracker: login, API, live updates, the web app"]
  tracker -- "internal API" --> gateway
  tracker -- "a tracker client per slot" --> multiserver
  gateway -- "runs" --> minecraft["minecraft: hosted Minecraft Dig servers"]
  gateway --> postgres[("postgres: accounts, sessions, events")]
  tracker --> postgres
```

| Part | What it is |
|---|---|
| `elixir/` (`apps/tracker`) | The tracker (Elixir, Phoenix): logins, the API, the dashboard's live data, the host commands (`randogeddon …`) |
| `elixir/` (`apps/gateway`) | The game host (Elixir): generates seeds, runs one MultiServer per running session (asleep without players), relays each game client and checks its slot password |
| `web/`, `shared-js/` | The dashboard (SvelteKit, TypeScript), installable as an app, and `shared/` as the JavaScript library its tests compare it with, with the themes' fonts |
| `bridge/` | Randogeddon Bridge (Go): for game clients without TLS, and the tunnel to a hosted Minecraft server |
| `database/`, `shared/` | The PostgreSQL schema (Flyway) and the API's types, shared by the others |
| `server/`, `gateway/` | The Kotlin tracker and gateway the Elixir ones replaced: only tested, they go once live has run well without them |
| `archipelago/`, `apworlds/` | Archipelago's wrappers (hint switches, spoiler and logic runs, the Minecraft host) and our World Locks APWorld |
| `demo/`, `scripts/` | Example sessions with simulated players; deploying, the demo, measuring, the audit |

## A session

1. **Create it** in the *Management panel* (the gear button): a session ID, the slots' YAMLs (or, for Administrators,
   a seed generated elsewhere), who plays each slot (or *Open to all*, or *Hosted* for a game with a server of its
   own), the locks, the hint and release options. It generates in the background; whoever creates it is its
   Session-Manager.
2. **Players are invited** by e-mail from the form, or picked from the accounts; they choose their name and password.
3. **Players log in** at `https://randogeddon.eratiem.net`. *Your connection* has the server, their slots with the
   passwords and the patch files; the dashboard shows the progress, the players, hints and the live feed.
4. **The game server** starts when the session is made, sleeps when nobody plays and wakes with the first player.
   The session ends by itself once every slot is done; its Session-Managers can pause, end, reopen or delete it.

Locked slots open when their key is found in another world; hints cost points or come from the games themselves; the
spoiler log, the available checks and the cheats are in the panel. All of it: [what it does](.docs/FEATURES.md).

| Role | What they do |
|---|---|
| Administrator | Everything: every session, the users, the APWorlds, the settings (through Authentik, or `randogeddon admins`) |
| Session-Manager | Their session: its game server and console, its people, its slots, cheats and spoiler log |
| Support | Helps a session's players: items, locations, free hints, its spoiler log |
| Player | Plays their slots; adds watchers and shares a read-only link |
| Watcher | Follows a session: dashboard, feed, hints |

## The server

```sh
git clone <this repo> /srv/randogeddon && cd /srv/randogeddon
cp .env.example .env     # the passwords, the domain, Traefik's names; see the comments in it
docker compose build     # needs BuildKit
docker compose up -d
docker compose exec tracker randogeddon admins --create <person>   # without single sign-on: the first Administrator
```

DNS needs `randogeddon.eratiem.net` and `*.randogeddon.eratiem.net`; Traefik routes both, with a wildcard certificate
(DNS challenge). The settings that matter most in `.env`:

| Setting | What it is |
|---|---|
| `POSTGRES_PASSWORD`, `INTERNAL_TOKEN` | The database's superuser, and the token between tracker and gateway |
| `TRACKER_DB_*`, `GATEWAY_DB_*` | The tracker's and the gateway's own database logins (optional: made and derived without) |
| `BASE_DOMAIN`, `TRAEFIK_*` | The public domain and Traefik's network, entrypoint and cert resolvers |
| `OIDC_*` | Administrators through Authentik (single sign-on) |
| `MAIL_*`, `TOTP_KEY` | The mail server for invitations, and the key of the two-factor secrets |
| `AP_VERSION`, `AP_COMMIT` | The Archipelago release the gateway image brings |
| `MINECRAFT_EULA` | `true`: the operator accepts Mojang's EULA, so hosted Minecraft Dig servers can run |

A release is deployed from its signed tag with `scripts/deploy.sh` (build, audit, push, dump, switch, check;
`--rollback` goes back to the last version that passed). The game servers save continuously; `docker compose down` and `up -d` keep the progress.
Traefik, Authentik, the database logins, mail, the live server, backups and updating Archipelago:
[running the server](.docs/OPERATIONS.md).

## Randogeddon Bridge

For a game whose client can't do TLS, and for a hosted Minecraft Dig server: the bridge runs on the player's PC, the
game connects to `localhost:<port>`, and the bridge takes it to the session over `wss://` with the slot's password
(the game's name and password don't matter). Download it under *Your connection* (Windows, Linux, macOS), create a key
there and paste it into the bridge's page; a key is a login for 30 days. It listens on `127.0.0.1` only and belongs on
a computer that is yours alone.

The builds aren't signed by a bought certificate, so the systems warn. Check a download against Randogeddon's key,
in the folder with *Checksums*, *Signature* and *Key* from beside the downloads. The key first: it comes from the
same place as the builds, so it only proves something once its fingerprint is the one written here (and shown under
*Your connection*, from the web app's own build), `SHA256:Y/hZRRTeTgoizXJ9CVzWCpIcr3RISfCy+STg3hp+v6w`; or take
`bridge/signing-key.pub` from this repository instead:

```sh
awk '{print $3, $4}' signing-key.pub | ssh-keygen -lf -     # must print the fingerprint above
ssh-keygen -Y verify -f signing-key.pub -I bridge@randogeddon -n randogeddon-bridge -s SHA256SUMS.sig < SHA256SUMS
sha256sum --ignore-missing -c SHA256SUMS     # macOS: shasum -a 256 --ignore-missing -c SHA256SUMS
```

The command line, the Minecraft tunnel and how it stays safe: [the bridge](.docs/FEATURES.md#randogeddon-bridge).

## Development

```sh
./scripts/demo.sh                                    # the stack locally, two sessions played by simulated players
./gradlew :shared:jvmTest :server:test :gateway:test :database:test  # unit tests (also run in the Docker build)
./gradlew :shared-js:assembleWeb && cd web && npm ci && npm run build   # the web app (web/build, served at /)
cd bridge && go test -race ./...                     # the bridge
```

Gradle 9.8.2, Kotlin 2.4, JDK 25; the images build on Linux, on Windows in WSL. A version is
`0.<phase>.<step>`: a PR's branch builds `-SNAPSHOT`, its merge is the release and gets the tag `v<version>`. Every text
is typed Kotlin in English and German (`shared/…/i18n/`). A new migration goes into `index.txt` beside it. Local
testing, measuring, the audit and the API: [development](.docs/DEVELOPMENT.md).

## Built with

Randogeddon stands on these, each under its own license:

| Where | What |
|---|---|
| Games | [Archipelago](https://github.com/ArchipelagoMW/Archipelago) (`MultiServer`, `Generate.py`, its worlds); for Minecraft Dig [Minecraft Forge](https://minecraftforge.net) and the [Minecraft AP Randomizer](https://github.com/jacobmix/Minecraft_AP_Randomizer) mod, on [Eclipse Temurin](https://adoptium.net) 17 |
| Tracker and gateway | [Elixir](https://elixir-lang.org) on [Erlang/OTP](https://www.erlang.org), [Phoenix](https://www.phoenixframework.org), [Bandit](https://github.com/mtrudel/bandit), [Ecto](https://github.com/elixir-ecto/ecto) with [Postgrex](https://github.com/elixir-ecto/postgrex), [Req](https://github.com/wojtekmach/req), [Mint](https://github.com/elixir-mint/mint), [argon2_elixir](https://github.com/riverrun/argon2_elixir) |
| The Kotlin ones (going) and the shared model | [Kotlin](https://kotlinlang.org), [Ktor](https://ktor.io), [kotlinx.coroutines](https://github.com/Kotlin/kotlinx.coroutines) and [kotlinx.serialization](https://github.com/Kotlin/kotlinx.serialization), [kaml](https://github.com/charleskorn/kaml), [Koin](https://insert-koin.io), [Exposed](https://github.com/JetBrains/Exposed), [Flyway](https://github.com/flyway/flyway), [HikariCP](https://github.com/brettwooldridge/HikariCP), the [PostgreSQL JDBC driver](https://jdbc.postgresql.org), [Bouncy Castle](https://www.bouncycastle.org) (Argon2id), [QR Code generator](https://github.com/nayuki/QR-Code-generator) (the two-factor setup), [SLF4J](https://www.slf4j.org) and [Logback](https://logback.qos.ch); native images with [GraalVM](https://www.graalvm.org) Community |
| Dashboard | [SvelteKit](https://svelte.dev/docs/kit) and [Svelte](https://svelte.dev), [TypeScript](https://www.typescriptlang.org), [Vite](https://vite.dev), [Vitest](https://vitest.dev), on [Node.js](https://nodejs.org) to build; `shared/` through [Kotlin/JS](https://kotlinlang.org/docs/js-overview.html); its fonts from [Google Fonts](https://fonts.google.com) and others (SIL OFL 1.1, Roboto and Roboto Slab Apache 2.0; each licence in `web/static/shared/fonts/licences/` and `web/static/fonts/licences/`) |
| Randogeddon Bridge | [Go](https://go.dev), [coder/websocket](https://github.com/coder/websocket), [x/term](https://pkg.go.dev/golang.org/x/term) |
| Running | [Docker](https://www.docker.com) and Compose, [PostgreSQL](https://www.postgresql.org), [Python](https://www.python.org), [Traefik](https://traefik.io) in front, optionally [Authentik](https://goauthentik.io) for the Administrators' single sign-on; Artifact Keeper as the registry |
| Building and checking | [Gradle](https://gradle.org), [Brotli](https://github.com/google/brotli), [Testcontainers](https://testcontainers.com), [osv-scanner](https://github.com/google/osv-scanner) (the dependencies' known flaws), [hadolint](https://github.com/hadolint/hadolint), [Playwright](https://playwright.dev) (the first screen's timing, the web app's browser tests), [Mailpit](https://github.com/axllent/mailpit) (mails in the local stack), [Mermaid](https://mermaid.js.org) (the diagrams) |
| Unwanted names | the word lists [LDNOOBW](https://github.com/LDNOOBW/List-of-Dirty-Naughty-Obscene-and-Otherwise-Bad-Words) (CC BY 4.0), [BadWords](https://github.com/FlacSy/badwords) (MIT), [Google Profanity Words](https://github.com/coffee-and-fun/google-profanity-words) (MIT), cleaned with [FrequencyWords](https://github.com/hermitdave/FrequencyWords) |

## License

Randogeddon is released under the [EraTiem-Network Non-Commercial License 1.0](LICENSE): free to use and to pass on
unchanged for non-commercial purposes; no modified copies, no paid use without a separate license
(info@eratiem.net). Archipelago and the libraries Randogeddon uses keep their own licenses.
