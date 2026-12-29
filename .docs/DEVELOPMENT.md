# Randogeddon: development

Trying it locally, building, testing and the API, as a compact reference. The README has the overview.

## Demo

```sh
./scripts/demo.sh        # starts the stack, creates two sessions (demo/a, demo/b) through the API, plays both
./scripts/demo.sh loop   # again and again: once both rounds are finished, new sessions start
./scripts/demo.sh stop   # stops the simulated players; `docker compose down` stops everything
DEMO_IMAGES=<version> ./scripts/demo.sh   # that version's published images, only the web app built here
```

- The demo builds its images. With `DEMO_IMAGES` it doesn't: the images come from the registry (`IMAGES`, as
  `scripts/deploy.sh` has it) and the web app from `web/` here, mounted over the tracker's
  (`docker-compose.web.yml`). For a change to the web app alone: the tracker and the gateway are that version's.

- **demo-a-…:** Alice three slots (two start locked), Bob two (one locked), and Risk of Rain 2 played by Bob and Carol
  together. **demo-b-…:** Dave and Erin, two slots each, mixed locks.
- `demo/simulate.py` plays each session through the gateway: checks quickly, then evenly, finds the keys on a
  schedule; every slot reaches its goal within `DEMO_MINUTES` (15). An unbeatable seed is retried with another one.
- Alice is the demo's admin (her password in `output/demo/admin.password`); the others' are printed once
  (`randogeddon logins --reset <name>` for a new one). http://localhost:8000.
- It builds the images (tracker, gateway, minecraft, one after another): Linux containers, on Windows in WSL.

## Local testing

```sh
export COMPOSE_FILE=docker-compose.yml:docker-compose.local.yml   # publishes 38281 + 8000, no Traefik
export POSTGRES_PASSWORD=local INTERNAL_TOKEN=local                # or in .env
docker compose up -d
docker compose exec tracker randogeddon admins --create Admin     # then ws://localhost:38281/<session-id>
```

The local overlay sets `ADMIN_PASSWORD_LOGIN=true` (an Administrator by password and two-factor, without single
sign-on).

A test seed without a ROM or an installed game: YAMLs like `name: Alice` / `game: APQuest` / `APQuest: {}`.

## Building and testing

Elixir 1.20 on Erlang/OTP 29, Node's current LTS and Go; or only Docker, whose image build runs all of these tests but
the two marked.

```sh
(cd elixir && mix test)                         # the gateway and the tracker (more below)
(cd web && npm test)                            # the web app (more below)
(cd web && npm run test:e2e)                    # its browser tests (not in the image build)
(cd bridge && go test -race ./...)              # the bridge
python -m unittest discover -s archipelago/tests  # the wrappers' tests (Linux)
cd elixir && TEST_DATABASE_URL=<url> mix test   # with the parts that need a PostgreSQL (not in the image build)
```

- Settings: environment variables, listed with their defaults in `config.ex` of the gateway and of the tracker
  (`elixir/apps/*/lib/randogeddon/*/`).
- **Names of Kotlin files** (`SessionAdmin.kt`, `StoresTest.kt`, "shared's …") in comments and in this folder's
  documents are the sources the Elixir server and the web app were rewritten from in Phase 26. They are in Git up to
  0.26.30: `git show v0.26.30:<path>` (`git ls-tree -r --name-only v0.26.30 | grep <file>` finds the path).
- The pictures in `.docs/map-preview/` show the generated map as it was laid out in 0.24; the test that drew them went
  with the Kotlin code.
- `./scripts/audit.sh [--images <tracker> <gateway> <minecraft>]` (without: the local build's images): the project's
  dependencies (Go, the web app's npm packages by `web/package-lock.json`, the Elixir server's Hex packages by
  `elixir/mix.lock`, the gateway's Python) looked up in OSV (osv-scanner, in Docker, pinned), the bridge's code and Go's
  standard library by govulncheck (in the bridge's build image), and the four images' operating system packages
  (reported only). Exit 0: nothing in the project's dependencies; 1: a finding there; 2: a part couldn't run. Accepted
  findings: `osv-scanner.toml`. A release runs it (`deploy.sh`); by hand when a dependency changes.
- **A real tracker pack** (an Administrator's upload, never in the repository): `REAL_PACK=<its zip> mix test
  test/randogeddon/gateway/real_pack_test.exs` in `elixir/apps/gateway/` reports what the reader takes of it; with
  `REAL_PACK_RUN=<folder>` it also writes the copy PopTracker runs on (with Randogeddon's Lua file), to try with
  PopTracker itself (`scripts/poptracker-spike/`: its stand-in server). The gateway's PopTrackers are tested with
  stand-in programs and a stand-in game server (`pop_tracker*_test.exs`); PopTracker itself only by hand.
- `./scripts/measure.sh [viewers] [seconds]` (WSL, the demo running): the page's sizes, the images, memory and CPU
  idle and with viewers, answer times, the first screen; `--build` times a build. Results: `MEASUREMENTS.md`.

## The Elixir server (elixir/)

The gateway (in its image since 0.26.11) and the tracker (since 0.26.25), rewritten from Kotlin in Phase 26 with the
same API and database. Python stays only where Archipelago's own code is needed (the zygotes, and the scripts in
`archipelago/`). Elixir 1.20 on Erlang/OTP 29 (the image `elixir:slim` by its moving tag, Debian trixie), a Mix umbrella
in `elixir/`:

- `apps/core`: what the gateway and the tracker share: how numbers and addresses are read, the database (`Repo`, the
  stores), the API's JSON rules (`ApiJson`) and models, the settings' cache (`Cached`)
- `apps/gateway`: the gateway: its settings (`Config`), its start (waits up to 2 minutes for the database), the internal
  API (Bandit and Plug, `INTERNAL_PORT`, `/internal`), Archipelago's processes as its own user and the session folders.
  Its release is `gateway` (`mix release gateway`)
- `apps/tracker`: the tracker: its settings (`Config`), the schema's Ecto migrations, the
  routes, the live state and the host's commands (`Cli`). Its release is `tracker` (`mix release tracker`), whose
  `bin/randogeddon` starts the tracker or, with a command, runs that. A session's big parts (the dashboard kept of
  it, its archive) are in `Dashboards`, read without a copy: whoever reads from ETS gets a copy of all of it
- **The shared folders' helper** (`apps/gateway/c_src/shared_folder.c`): the session folders are written by
  Archipelago's user too, so the gateway never follows a link there, which Erlang's file functions can't promise; a
  small C program run as a Port does it (`SharedFolder`). `mix compile` builds it with `cc` (or `CC`) on Linux; on
  Windows or without a compiler it is left out with a message, and its tests (tags `linux`, `shared_folder`) with it
- **The game servers' zygote** (`archipelago/zygote.py`, `Zygote`, `GameServer`): one per Archipelago release, forking
  each game server from MultiServer and the worlds loaded once. Its Elixir tests run the real `zygote.py` with a
  stand-in for serve.py where `python3` is found (tag `python`); the Python tests (`archipelago/tests/test_zygote.py`)
  run in the image's `python-tests` stage
- **The relay** (`Relay`, `WsClient`): its tests run a stand-in MultiServer (Bandit with WebSock,
  `test/support/stand_in_multi_server.ex`) and a real WebSocket client (Mint, `test/support/test_client.ex`) on
  free local ports; the shared-folder parts (`SlotPasswordCache`, `KeptRoom`) are tagged `linux` and `shared_folder`
- The schema is the tracker's: Ecto migrations (`apps/tracker/priv/repo/migrations`), which it runs at its start
  (`Migrations`). They are numbered on from Flyway's, which made the schema until 0.26.25: a database from before, such
  as a restored dump, is taken over (what Flyway ran is marked as run, the rest runs). Flyway's own SQL files are kept
  for the test of that alone (`apps/tracker/test/fixtures/flyway/`, never changed). The gateway's pool has 3
  connections, its role allows 6 (`gateway_role.ex`)

```sh
cd elixir
mix deps.get                       # as elixir/mix.lock pins them (the image: mix deps.get --check-locked)
mix compile --warnings-as-errors
mix format --check-formatted
mix credo --strict                 # a @spec on every public function, too
mix dialyzer                       # the first run makes its PLTs in priv/plts (minutes)
mix test                           # without TEST_DATABASE_URL the stores' tests are left out
# The stores against a real PostgreSQL: a superuser's URL; each run makes a database of its own with the tracker's
# migrations and the gateway's role as the tracker grants it, tests connected AS that role, and drops both
TEST_DATABASE_URL=postgresql://postgres:<password>@localhost:5432/postgres mix test
```

- The image build runs all of these but the stores' tests (stage `elixir-tests` in the `Dockerfile`); the
  gateway's image isn't built unless they pass.
- **The contract samples** (`contract/gateway/`, `contract/tracker/`): each file is one model of the gateway's or the
  tracker's API as it is on the wire. The Elixir tests read each into its model and write it back, or write it from its
  value (`contract_test.exs` in `apps/core` and `apps/tracker`); the web app's hold the browser tests' made-up answers
  (`web/e2e/fixtures/`) to them (`web/src/lib/shared/contract.test.ts`): a field no sample has fails. A model one of the
  servers sends or takes gets its sample, and its place in the test; a new fixture gets its line in the web app's.
- **A changed dependency**: `mix deps.update <name>` changes `elixir/mix.lock`; review its diff (Hex checks every
  package against its checksum there). `./scripts/audit.sh` looks the lock up in OSV.
- The project's version is in `elixir/VERSION`, for the bridge and the web app too; Mix gets it in
  SemVer (a fourth part as build metadata: `0.26.2.1` is `0.26.2+1`).

## The web app

SvelteKit with TypeScript in `web/`, built as static files the tracker serves at `/`. Everything a page doesn't draw
itself comes through `web/src/lib/shared.ts`: the app's rules, texts and themes in `web/src/lib/shared/`, which don't
know the pages and are tested on their own (the server's answers are read by `json.ts`).

```sh
cd web
npm ci                             # the packages exactly as package-lock.json has them (Node: package.json's engines)
npm run dev                        # the dev server with hot reload (its address printed)
npm run check                      # svelte-check: TypeScript and the components
npm test                           # unit tests (Vitest)
npm run test:e2e                   # browser tests (Playwright; once: npx playwright install chromium)
npm run build                      # web/build: what the tracker serves at /
```

- `npm run styles` (by itself before `dev` and `build`) writes `themes.css` and `fonts.css` into
  `web/static/shared/`, made of `web/src/lib/shared/themes.ts`; they aren't in Git.
- The tracker serves the folder `WEB_DIR` at `/`; without a build there the pages answer 404, the API is as ever. A new
  build is taken without a restart: the content policy's hash of its start script (below) is read again when
  `index.html` changes. `/next` and everything below it lead to `/`.
- **The content policy:** every page gets a strict policy plus the `sha256` hash of each inline `<script>` in the
  served `index.html` (SvelteKit's start script), which the tracker computes from the file itself (`WebApp`);
  nothing is written by hand. So no other inline script, no `eval`, no WebAssembly, no `data:` or `blob:` sources
  (Vite's `assetsInlineLimit` is 0), fonts and icons only as the app's own files. The API's answers get the same
  policy without hashes.
- **Caching:** `_app/immutable/` (named after their content) a year; everything else (`index.html`, `sw.js`, the
  manifest, the icons, the themes' files) is revalidated.
- **Installed and offline:** `manifest.webmanifest`, `icons/` and the service worker `sw.js` (`web/static/`) are at
  the addresses the old app had them, so an app installed from the old one takes the new one by itself. The worker
  keeps only the app's own files (network first, never the API), the current build's and the one before; offline
  the page opens with the last loaded one.
- **The themes' fonts** are in `web/static/shared/fonts/` (with their licences); the tracker also answers
  `/fonts/<file>` with them, where Randogeddon Bridge fetches them.
- **A changed npm dependency:** `npm install <package>@<exact version>` in `web/` (exact versions, no ranges), review
  the `package-lock.json` diff, commit both; the image build installs only from the lock (`npm ci`) and stops when it
  doesn't fit `package.json`. `./scripts/audit.sh` looks the lock's packages up.
- The image builds it in its `node` stage (`Dockerfile`): `npm ci`, `check`, `test`, `build`; the browser
  tests need the running stack and aren't part of it.

## The mark

Randogeddon's mark (a die falling like a meteor) is kept as SVG in `logo/`: `mark.svg` (the full form, a box of 128
units, no ground of its own) and `mark-small.svg` (for 24 px and below: a larger die, a shorter fire);
`icon-maskable.svg` and `icon-square.svg` put it on the app's near black for the two icons whose platforms fill or
cut the ground themselves. Made from them, and to be made again when the mark changes: the web app's icons
(`web/static/icons/`: `icon.svg` is the small form, also `web/static/favicon.svg`; `icon-192.png` and `icon-512.png` the
bare mark, `icon-maskable-512.png`, `apple-touch-icon.png`), `logo/mark-1024.png`, `logo/randogeddon.ico` (the small
form at 16, 24, 32 and 48 px, the full one at 64 and 256 px, each a PNG picture) with its copy
`bridge/winres/randogeddon.ico`, and the bridge page's copies `bridge/ui/mark.svg` and `mark-small.svg`. The web app
draws the mark itself (`web/src/lib/ui/Logo.svelte`, the same shapes): a change of the mark is made there as well.
The mark is never recoloured.

The bridge's Windows builds get the icon in the image's stage `bridge`: `go run ./winres winres/randogeddon.ico
<arch> rsrc_windows_<arch>.syso` writes a resource object into the main package, which Go links into that
architecture's build by its name (not committed; the same command inside `bridge/` before a local Windows build).

## Versions

`0.<phase>.<step>` while in development: the phase as in `TODO.md`, the step its PR. A branch builds `-SNAPSHOT`, its
last commit before the merge drops it, the merge is tagged `v<version>` (signed). A follow-up to a merged step gets a
fourth number (`0.8.2.1`). A PR with docs only (the TODO, a phase's close) gets no version. `CHANGELOG.md` lists every
version by phase.

A release's deploy pushes its images as `<version>` and `latest` (other commits as `<commit>` and `edge`), publishes
Randogeddon Bridge (`scripts/publish-bridge.sh`: Artifact Keeper at `BRIDGE_REGISTRY`, `randogeddon-bridge/<version>/`,
with `SHA256SUMS` signed) and makes a GitHub release with its CHANGELOG part (before 1.0.0 a pre-release without
files). `--dry-run` shows what it would do.

Every version's PR also writes its short summary for Discord, in English and in German: a section `## <version>` in
`.docs/discord/CHANGELOG.en.md` and in `.docs/discord/CHANGELOG.de.md` (how, at each file's head; with its heading 2000
characters at most). A release checks both before it publishes anything (`scripts/discord-changelog.sh <version>
--check`, run by `publish-bridge.sh`); they are posted, each as one message into its language's forum post, when the
live server is switched to the version (since 0.24.19: `scripts/discord-changelog.sh --live <version>`, run by
`deploy.sh` after the switch's check, with every version live skipped; `--dry-run` sends nothing).

## Texts and languages

The web app's texts are in `web/src/lib/shared/texts/`: a file per area with its English and its German object (listed
in `index.ts`), the English one's shape the type the German one has to fill; a text with values is a function; feed
lines are templates with marks (`{sender} sent {item} to {receiver}`). The pages read them by `t()`; the server's
refusals are codes worded in `problems.ts`. The mails' words are the server's.

- **A new text:** its English, then its German words (svelte-check stops before). `texts.test.ts` checks that no text
  drops a value and the templates' marks match.
- **A new language:** its code in `language.ts`, an object per area, its entry in `texts/index.ts`.

## API

All under `/api`, JSON; without a login 401, for someone else's session 403. `GET /healthz` is open.

| Area | Routes |
|---|---|
| Login | `POST /api/login` (name or address, password; with two-factor `{"next": "code"\|"setup"}` for `…/code`, `…/setup`, `…/setup/confirm`), `POST /api/logout`; single sign-on `GET /api/login/options`, `/api/login/oidc`, `…/callback`, `POST …/backchannel`, `…/updated`, `…/deleted`; `POST /api/login/link` (a CLI login) |
| Sign-up | `GET /api/invitations/<token>`, `POST /api/signup`, `POST /api/email/confirm` |
| A forgotten password | `POST /api/login/forgot` (the hidden address), `POST /api/login/forgot/send` (always 204), `GET /api/login/reset/<token>`, `POST /api/login/reset` |
| Account | `GET /api/account`; `PUT …/name`, `…/password`, `…/auto-delete`; `POST …/email`, `…/2fa/setup`, `…/2fa/enable`, `…/2fa/disable`, `…/2fa/codes`; bridge keys `/api/account/bridge-keys` |
| Sessions | `GET /api/me`, `/api/sessions`; per session `…/state`, `…/stream` (SSE), `…/player/<slot>`, the long lists by ranges (`from`, `count` ≤ 200, `q`; answered with the `total`) `…/events?slots=&kind=` (the feed's kept events, newest first), `…/player/<slot>/checks?list=available|missing`, `…/player/<slot>/items?list=sent|received`, `…/player/<slot>/pack`, `…/pack/maps/<n>`, `…/pack/logic` (the pack's own logic: asked every few seconds at most, kept a second per slot), `…/connection`, `…/archive`, `…/spoiler`, `…/spoiler/log?from=&count=` (≤ 400), `…/spoiler/search?q=` (one at a time per user), `…/files`, `…/files/<name>` |
| Managing | `/api/manage`, `/api/sessions/new` (`/id?id=`), `POST /api/sessions`; `/api/sessions/<id>/manage/…`, `…/people`, `…/support`, `…/watchers`, `…/share`; Administrators `/api/admin/sessions`, `…/users`, `…/settings` |
| Share link | `/api/watch/<token>/state`, `…/stream`, `…/player/<slot>`, and the same range routes (`…/events`, `…/player/<slot>/checks`, `…/items`) (no login) |
| Bridge | with a key (`Authorization: Bearer`): `GET /bridge/info`, `/bridge/me`, `/bridge/sessions`, `…/<id>/connection`, `DELETE /bridge/key`; builds `GET /downloads/bridge`, `…/<file>` (open) |
