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
  `scripts/deploy.sh` has it) and the web app from Gradle here, mounted over the tracker's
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
sign-on); a tracker run without it (`./gradlew :server:run`) needs it in its environment for one.

A test seed without a ROM or an installed game: YAMLs like `name: Alice` / `game: APQuest` / `APQuest: {}`.

## Building and testing

Gradle 9.8.2 (wrapper), Kotlin 2.4, JDK 25; a Maven mirror as `randogeddon.maven` in `~/.gradle/gradle.properties` (or
`RANDOGEDDON_MAVEN`), its login from your init script.

```sh
./gradlew :shared:jvmTest :server:test :gateway:test :database:test  # unit tests (also in the Docker build)
./gradlew :shared-js:jsTest                     # shared as the new web app's JavaScript library (also there)
#   the web app's pure functions (routes, retry waits, ...) are in shared's package `web` and tested there
#   the map's layout and lines are among them (web/WorldMap.kt): its test also writes each of its maps as a page to
#   shared/build/map-preview/*.html, a sketch by the canvas's rules, not the canvas. The pictures in
#   .docs/map-preview/ are those pages in a browser at the map's size (width and height in the page's <svg>): made
#   again after a change to the layout or the lines' look
python -m unittest discover -s archipelago/tests  # the wrappers' tests (also in the Docker build; Linux)
./gradlew :database:integrationTest             # against PostgreSQL (Testcontainers, Linux Docker)
./gradlew :server:integrationTest               # the tracker's classes on PostgreSQL, a fake gateway and mailer
./gradlew :server:run                           # tracker on :8000 (web/build if built); DB_USER, DB_PASSWORD
AP_ROOT=<one Archipelago checkout per release> ./gradlew :gateway:run   # gateway on :38281
```

- Settings: `server/…/application.yaml` and `gateway/…/application.yaml`, each with the environment variable that
  overrides it.
- A new migration in `database/src/main/resources/db/migration` is also listed in its `index.txt` (a native image
  can't scan the classpath; a test checks it).
- **A changed dependency** (a library, a plugin, Gradle itself) needs `gradle/verification-metadata.xml` made
  again, or the build stops naming what it doesn't know: `./gradlew --write-verification-metadata sha256 <the tasks
  that resolve it>` (for everything: the unit and integration tests and `:shared-js:assembleWeb`, in
  WSL and once on Windows for its own downloads; for the image build's exact set, the Dockerfile's
  `verification-metadata` stage with `--build-arg GRADLE_VERIFICATION=sha256 --output type=local,dest=gradle`).
  Review the diff. Gradle itself: `./gradlew wrapper --gradle-version <x> --distribution-type bin
  --gradle-distribution-sha256-sum <sum>`.
- **A Kotlin update** changes the plugin's npm tooling (webpack and the rest), and the image build stops naming its
  new hash: build `:shared-js:assembleWeb` once, copy `~/.kotlin/kotlin-npm-tooling/yarn/<hash>/yarn.lock` to
  `kotlin-js-store/kotlin-npm-tooling/<hash>/`, review it against the old one and delete the old folder. The
  project has no npm dependencies of its own; if it gets one, the build stops until the changed lock
  (`kotlin-js-store/yarn.lock`) is committed.
- `./scripts/audit.sh [--images <tracker> <gateway> <minecraft>]` (without: the local build's images): the
  project's dependencies (Go, the JVM and Kotlin libraries, the new web app's npm packages by
  `web/package-lock.json`, the Elixir server's Hex packages by `elixir/mix.lock`, the gateway's Python) looked up in
  OSV (osv-scanner, in Docker, pinned), the bridge's code and Go's standard library by govulncheck (in the bridge's
  build image), and the four images' operating system packages (reported only). Exit 0: nothing in the project's
  dependencies; 1: a finding there; 2: a part couldn't run. Accepted findings: `osv-scanner.toml`. A release runs it
  (`deploy.sh`); by hand when a dependency changes. `GRADLE_DEPENDENCIES=<file>` where Gradle and Docker are apart.
- **A real tracker pack** (an Administrator's upload, never in the repository): `REAL_PACK=<its zip>
  ./gradlew :gateway:test --tests '*RealPackTest'` reports what the reader takes of it
  (`gateway/build/real-pack-report.txt`); with `REAL_PACK_RUN=<folder>` it also writes the copy PopTracker runs on
  (with Randogeddon's Lua file), to try with PopTracker itself (`scripts/poptracker-spike/`: its stand-in server). The
  gateway's PopTrackers are tested with stand-in programs and a stand-in game server (`PopTrackers*Test`,
  `PopTrackerEntryTest`); PopTracker itself only by hand.
- `./scripts/measure.sh [viewers] [seconds]` (WSL, the demo running): the page's sizes, the images, memory and CPU
  idle and with viewers, answer times, the first screen; `--build` times a build. Results: `MEASUREMENTS.md`.

## The Elixir server (elixir/)

The server rewritten in Elixir (Phase 26, `TODO.md`): the gateway (in its image since 0.26.11) and
the tracker (since 0.26.25), each built beside the Kotlin one (`gateway/`, `server/`) over several versions with the
same API and database. The Kotlin ones are only tested now, until they go. Python stays only where Archipelago's own
code is needed (the zygotes, and the scripts in `archipelago/`). Elixir 1.20 on Erlang/OTP 29 (the image
`elixir:slim` by its moving tag, Debian trixie), a Mix umbrella in `elixir/`:

- `apps/core`: what the gateway and the tracker share: numbers and addresses read as the Kotlin code reads them, the
  database (`Repo`, the stores the gateway uses, each mirroring its Kotlin store in `database/`), the JSON rules of
  shared's `ApiJson` and the models, the settings' cache (`Cached.kt`)
- `apps/gateway`: the gateway: its settings (every one of `gateway/.../application.yaml`, the same environment
  variables and checks), its start (waits up to 2 minutes for the database, as the Kotlin gateway), the internal API
  (Bandit and Plug, `INTERNAL_PORT`, `/internal`), Archipelago's processes as its own user and the session folders.
  Its release is `gateway` (`mix release gateway`)
- `apps/tracker`: the tracker: its settings (`server/.../application.yaml`'s), the schema's Ecto migrations, the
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
- The schema is the tracker's: Ecto migrations (`apps/tracker/priv/repo/migrations`), numbered on from Flyway's, whose
  database it takes over at its first start (`Migrations`). The gateway's pool has 3 connections, its role
  allows 6 (`GatewayRole.kt`). Unlike the Kotlin gateway it doesn't drop the sessions' open counts at its start while
  the Kotlin gateway runs on the same database

```sh
cd elixir
mix deps.get                       # as elixir/mix.lock pins them (the image: mix deps.get --check-locked)
mix compile --warnings-as-errors
mix format --check-formatted
mix credo --strict                 # a @spec on every public function, too
mix dialyzer                       # the first run makes its PLTs in priv/plts (minutes)
mix test                           # without TEST_DATABASE_URL the stores' tests are left out
# The stores against a real PostgreSQL: a superuser's URL; each run makes a database of its own with the migrations
# (in index.txt's order) and the gateway's role as GatewayRole.kt grants it, tests connected AS that role, drops both
TEST_DATABASE_URL=postgresql://postgres:<password>@localhost:5432/postgres mix test
```

- The image build runs all of these but the stores' tests (stage `elixir-tests` in `kotlin.Dockerfile`); the
  gateway's image isn't built unless they pass.
- **The contract samples** (`contract/gateway/`): each file is one model of the gateway's API as shared's `ApiJson`
  encodes it. The Elixir tests read each into its model and write it back (`contract_test.exs`); shared's
  `GatewayContractTest.kt` encodes its sample objects and compares them with the same files. A model the gateway
  sends or takes gets its sample, and its place in both tests.
- **A changed dependency**: `mix deps.update <name>` changes `elixir/mix.lock`; review its diff (Hex checks every
  package against its checksum there). `./scripts/audit.sh` looks the lock up in OSV.
- The project's version is in `elixir/VERSION` as well (the image will set `RANDOGEDDON_VERSION`); Mix gets it in
  SemVer (a fourth part as build metadata: `0.26.2.1` is `0.26.2+1`).

## The web app

SvelteKit with TypeScript in `web/`, built as static files the tracker serves at `/` (from 0.25.10; built at `/next/`
beside the old app from 0.25.3, the user's choice of 2026-12-15). Everything it doesn't draw itself comes through
`web/src/lib/shared.ts`. Behind it, `shared/` moves to TypeScript area by area (0.26.26 to 0.26.30): the texts, the
themes with their fonts and stylesheets, the version, the routes, the login, the sessions' page, *Your account*, the
Administrators' sections, a session's dashboard with the Watch page and its long lists, and the spoiler log are the
app's own (`web/src/lib/shared/`, the server's answers read by `json.ts`); the rest still comes from `shared/` as a
JavaScript library (`shared-js/`, the npm package `@randogeddon/shared`), which Gradle builds first; `web/package.json`
takes it from there (`file:` link). The old app (Compose, Kotlin/Wasm) is deleted since 0.26.1.

```sh
./gradlew :shared-js:assembleWeb   # shared-js/build/web: lib/ (the package), compare/ (anew after shared)
cd web
npm ci                             # the packages exactly as package-lock.json has them (Node: package.json's engines)
npm run dev                        # the dev server with hot reload (its address printed)
npm run check                      # svelte-check: TypeScript and the components
npm test                           # unit tests (Vitest)
npm run test:e2e                   # browser tests (Playwright; once: npx playwright install chromium)
npm run build                      # web/build: what the tracker serves at /
```

- **While both exist**, `npm test` compares the app's own TypeScript with the Kotlin it replaces (`kotlin.test.ts`):
  `:shared-js:writeCompare` writes every text of both languages, called with every kind of value, and both
  stylesheets into `shared-js/build/web/compare/`. A text or a colour changed in one place is changed in the other.
  `kotlin-app.test.ts` and `kotlin-session.test.ts` call the Kotlin library itself beside the app's own functions, with
  the same answers (also spoilt ones, and sessions made up at random) and the same input.
- `npm run styles` (by itself before `dev` and `build`) writes `themes.css` and `fonts.css` into
  `web/static/shared/`, made of `web/src/lib/shared/themes.ts`; they aren't in Git.

- `./gradlew :server:run` serves `web/build` at `/` if it is there (`WEB_DIR`, default `web/build`); without it the
  pages answer 404, the API is as ever. A new build is taken without a restart: the content policy's hash of its
  start script (below) is read again when `index.html` changes. `/next` and everything below it lead to `/`.
- **The content policy:** every page gets a strict policy plus the `sha256` hash of each inline `<script>` in the
  served `index.html` (SvelteKit's start script), which the tracker computes from the file itself (`WebApp.kt`);
  nothing is written by hand. So no other inline script, no `eval`, no WebAssembly, no `data:` or `blob:` sources
  (Vite's `assetsInlineLimit` is 0), fonts and icons only as the app's own files. The API's answers get the same
  policy without hashes.
- **Caching:** `_app/immutable/` (named after their content) a year; everything else (`index.html`, `sw.js`, the
  manifest, the icons, the themes' files) is revalidated.
- **Installed and offline:** `manifest.webmanifest`, `icons/` and the service worker `sw.js` (`web/static/`) are at
  the addresses the old app had them, so an app installed from the old one takes the new one by itself. The worker
  keeps only the app's own files (network first, never the API), the current build's and the one before; offline
  the page opens with the last loaded one.
- **The themes' fonts** are in `web/static/shared/fonts/` (with their licences); the tracker also answers `/fonts/<file>` with them, where Randogeddon Bridge fetches them.
- **A changed npm dependency:** `npm install <package>@<exact version>` in `web/` (exact versions, no ranges), review
  the `package-lock.json` diff, commit both; the image build installs only from the lock (`npm ci`) and stops when it
  doesn't fit `package.json`. `./scripts/audit.sh` looks the lock's packages up.
- The image builds it in its `node` stage (`kotlin.Dockerfile`): `npm ci`, `check`, `test`, `build`; the browser
  tests need the running stack and aren't part of it.

## Native build

No image takes a native executable since 0.26.25 (the Elixir tracker). What the Kotlin apps still have of it, until they
go: GraalVM CE 25, the root `build.gradle.kts`'s setup:

- `-march=x86-64-v3` (AVX2; the live server's i7-8700 has no AVX-512); `-PnativeMarch=native` only on that machine.
- `-Ob` for `-SNAPSHOT`, `-O3` for releases (`-PnativeOptimization=quick|release`).
- native-image's heap is capped at 6 GB (`-PnativeMaxHeap`; empty: its default, three quarters of the machine's memory).
- `--static-nolibc`: only glibc linked dynamically (built on glibc 2.34, run on 2.36).
- Not cross-compiled: in WSL with GraalVM 25 (`./gradlew :server:nativeCompile :gateway:nativeCompile`).
- Reflection and resources the libraries don't cover: `*/src/main/resources/META-INF/native-image/`. After adding a
  library: `./gradlew -Pagent=standard :server:run` (use it, stop it), then `:server:metadataCopy`, and review.
- Every `@Serializable` type of `shared` a route answers or receives (`call.respond`, `call.receive`) must be in its
  module's `reachability-metadata.json` (the type with its `Companion` field, and `$Companion.serializer()`): Ktor
  finds its serializer by reflection, which the JVM tests don't notice and the native image answers with a 500.
  `NativeImageMetadataTest` (server and gateway) checks each type named on such a line; an answer that is a
  function's result names its type: `call.respond<GameIconIndex>(icons.list())`.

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
`discord/CHANGELOG.en.md` and in `discord/CHANGELOG.de.md` (how, at each file's head; with its heading 2000
characters at most). A release checks both before it publishes anything (`scripts/discord-changelog.sh <version>
--check`, run by `publish-bridge.sh`); they are posted, each as one message into its language's forum post, when the
live server is switched to the version (since 0.24.19: `scripts/discord-changelog.sh --live <version>`, run by
`deploy.sh` after the switch's check, with every version live skipped; `--dry-run` sends nothing).

## Texts and languages

The web app's texts are in `web/src/lib/shared/texts/`: a file per area with its English and its German object (listed
in `index.ts`), the English one's shape the type the German one has to fill; a text with values is a function; feed
lines are templates with marks (`{sender} sent {item} to {receiver}`). The pages read them by `t()`; the server's
refusals are codes worded in `problems.ts`. The mails' words are the server's.

- **A new text:** its English, then its German words (svelte-check stops before), and until 0.26.30 the same in
  Kotlin's `shared/…/shared/i18n/`, which the Kotlin library's own answers still take their words from.
  `texts.test.ts` checks that no text drops a value and the templates' marks match.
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
