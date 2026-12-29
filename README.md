# Randogeddon

<img src="logo/mark.svg" alt="Randogeddon's mark: a die falling like a meteor" width="120" align="right">

A self-hosted [Archipelago](https://archipelago.gg) multiworld server (AP **0.6.8**) with a live dashboard. Several
sessions run at once, each with its own game server at `<session-id>.randogeddon.eratiem.net:443` and a password per
slot. The dashboard is at `randogeddon.eratiem.net` and needs a login.

A **player** is a person with a login; a **slot** is one YAML, one game of the multiworld, played by one or more
players (Archipelago calls a slot "player").

More: [what it does](.docs/FEATURES.md) · [running the server](.docs/OPERATIONS.md) ·
[development](.docs/DEVELOPMENT.md) · [Lockageddon](.docs/LOCKAGEDDON.md) · [plans](.docs/TODO.md) ·
[changelog](CHANGELOG.md)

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

| Folder | What it is |
|---|---|
| `elixir/apps/tracker` | Logins, the API, the dashboard's live data, the host commands (`randogeddon …`); Phoenix |
| `elixir/apps/gateway` | Generates seeds, runs the game servers, relays the game clients |
| `web/` | The dashboard (SvelteKit, TypeScript), installable as an app |
| `bridge/` | Randogeddon Bridge (Go) |
| `archipelago/`, `apworlds/` | The Python around Archipelago, and our lock APWorlds |
| `contract/` | Samples of what the parts send each other, for the tests |
| `docker/`, `scripts/`, `demo/` | The images' start scripts; deploy, audit, measure; example sessions |

## A session

1. **Create it** in the *Management panel* (the gear button): an ID, one YAML per slot, who plays each, the locks
   and options. Whoever creates it is its Session-Manager.
2. **Players** are picked from the accounts or invited by e-mail.
3. **They connect** with the server, slot password and patch files under *Your connection*.
4. **The game server** sleeps when nobody plays and wakes with the first player. The session ends by itself once
   every slot is done.

| Role | What they do |
|---|---|
| Administrator | Everything: every session, the users, the APWorlds, the settings |
| Session-Manager | Their session: its game server and console, people, slots, cheats, spoiler log |
| Support | Helps a session's players: items, locations, free hints, the spoiler log |
| Player | Plays their slots; adds watchers and shares a read-only link |
| Watcher | Follows a session: dashboard, feed, hints |

## The server

```sh
git clone <this repo> /srv/randogeddon && cd /srv/randogeddon
cp .env.example .env     # set the passwords, the domain, Traefik's names and TRUSTED_PROXIES
docker compose build     # needs BuildKit
docker compose up -d
```

DNS needs `randogeddon.eratiem.net` and `*.randogeddon.eratiem.net`; Traefik routes both, with a wildcard certificate
(DNS challenge). Administrators log in through Authentik (`OIDC_*`). For local testing only:
`ADMIN_PASSWORD_LOGIN=true` and `docker compose exec tracker randogeddon admins --create <person>`.

`scripts/deploy.sh` deploys a release from its signed tag; `--rollback` goes back. `docker compose down` and `up -d`
keep all progress. Settings, Authentik, mail, backups and updates: [running the server](.docs/OPERATIONS.md).

## Randogeddon Bridge

For game clients without TLS and for hosted Minecraft Dig servers: it runs on the player's PC, the game connects to
`localhost:<port>`. Download it under *Your connection*, create a key there and paste it into the bridge's page.
Use it only on a computer that is yours alone. More: [the bridge](.docs/FEATURES.md#randogeddon-bridge).

The builds have no bought certificate, so Windows and macOS warn. To check a download, put *Checksums*, *Signature*
and *Key* from beside it in the same folder. The key's fingerprint must be
`SHA256:Y/hZRRTeTgoizXJ9CVzWCpIcr3RISfCy+STg3hp+v6w` (or take `bridge/signing-key.pub` from this repository):

```sh
awk '{print $3, $4}' signing-key.pub | ssh-keygen -lf -     # must print the fingerprint above
ssh-keygen -Y verify -f signing-key.pub -I bridge@randogeddon -n randogeddon-bridge -s SHA256SUMS.sig < SHA256SUMS
sha256sum --ignore-missing -c SHA256SUMS     # macOS: shasum -a 256 --ignore-missing -c SHA256SUMS
```

## Development

```sh
./scripts/demo.sh                                    # the stack locally, two sessions played by simulated players
(cd elixir && mix deps.get && mix test)              # the gateway and the tracker
(cd web && npm ci && npm test && npm run build)      # the web app (into web/build)
(cd bridge && go test -race ./...)                   # the bridge
```

Needs Elixir 1.20 on Erlang/OTP 29, Node's current LTS and Go; on Windows, WSL. The rest:
[development](.docs/DEVELOPMENT.md).

## Built with

Each under its own license:

- **Games:** [Archipelago](https://github.com/ArchipelagoMW/Archipelago) and its worlds,
  [PopTracker](https://github.com/black-sliver/PopTracker) (GPL-3.0), [Minecraft Forge](https://minecraftforge.net),
  [Minecraft AP Randomizer](https://github.com/jacobmix/Minecraft_AP_Randomizer),
  [Eclipse Temurin](https://adoptium.net)
- **Server:** [Elixir](https://elixir-lang.org), [Erlang/OTP](https://www.erlang.org),
  [Phoenix](https://www.phoenixframework.org), [Bandit](https://github.com/mtrudel/bandit),
  [Ecto](https://github.com/elixir-ecto/ecto), [Postgrex](https://github.com/elixir-ecto/postgrex),
  [Req](https://github.com/wojtekmach/req), [Mint](https://github.com/elixir-mint/mint),
  [argon2_elixir](https://github.com/riverrun/argon2_elixir), [Python](https://www.python.org),
  [PostgreSQL](https://www.postgresql.org), [Docker](https://www.docker.com), [Traefik](https://traefik.io),
  [Authentik](https://goauthentik.io), Artifact Keeper
- **Dashboard:** [Svelte and SvelteKit](https://svelte.dev), [TypeScript](https://www.typescriptlang.org),
  [Vite](https://vite.dev), [Vitest](https://vitest.dev), [Node.js](https://nodejs.org); fonts from
  [Google Fonts](https://fonts.google.com) and others (SIL OFL 1.1 or Apache 2.0, see `web/static/fonts/licences/` and
  `web/static/shared/fonts/licences/`)
- **Bridge:** [Go](https://go.dev), [coder/websocket](https://github.com/coder/websocket),
  [x/term](https://pkg.go.dev/golang.org/x/term)
- **Building and checking:** [Credo](https://github.com/rrrene/credo),
  [Dialyxir](https://github.com/jeremyjh/dialyxir), [Brotli](https://github.com/google/brotli),
  [osv-scanner](https://github.com/google/osv-scanner), [hadolint](https://github.com/hadolint/hadolint),
  [Playwright](https://playwright.dev), [Mailpit](https://github.com/axllent/mailpit),
  [Mermaid](https://mermaid.js.org)
- **Unwanted names:** [LDNOOBW](https://github.com/LDNOOBW/List-of-Dirty-Naughty-Obscene-and-Otherwise-Bad-Words)
  (CC BY 4.0, changed), [BadWords](https://github.com/FlacSy/badwords) (MIT),
  [Google Profanity Words](https://github.com/coffee-and-fun/google-profanity-words) (MIT), cleaned with
  [FrequencyWords](https://github.com/hermitdave/FrequencyWords)

## License

[EraTiem-Network Non-Commercial License 1.0](LICENSE): free to use and to pass on unchanged for non-commercial
purposes; no modified copies, no paid use without a separate license (info@eratiem.net). Archipelago and the
libraries keep their own licenses.
