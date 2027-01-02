# Randogeddon: development

Trying it locally, building, testing and the API. The README has the overview, [OPERATIONS.md](OPERATIONS.md) the
server.

## Demo

```sh
./scripts/demo.sh        # builds and starts the stack, creates two sessions (demo/a, demo/b), plays both
./scripts/demo.sh loop   # again and again: once both rounds are finished, new sessions start
./scripts/demo.sh stop   # stops the simulated players; `docker compose down` stops everything
DEMO_IMAGES=<version> ./scripts/demo.sh   # that version's published images, only the web app built here
```

- Dashboard: http://localhost:8000, mails: http://localhost:8025. Linux containers, on Windows in WSL.
- **`DEMO_IMAGES`** takes the images from the registry (`IMAGES`, as `scripts/deploy.sh` has it) and mounts
  `web/build` over the tracker's web app (`docker-compose.web.yml`): for a change to the web app alone.
- **demo-a-…:** Alice three slots (two start locked), Bob two (one locked), Bob and Carol together Risk of Rain 2.
  **demo-b-…:** Dave and Erin, two slots each, mixed locks. `demo/simulate.py` plays them; every slot reaches its goal
  within `DEMO_MINUTES` (15).
- Alice is the admin (password in `output/demo/admin.password`); the others' passwords are printed once, a new one:
  `docker compose exec tracker randogeddon logins --reset <name>`.

## Local testing

```sh
export COMPOSE_FILE=docker-compose.yml:docker-compose.local.yml   # publishes 38281 + 8000 on 127.0.0.1, no Traefik
export POSTGRES_PASSWORD=local INTERNAL_TOKEN=local                # or in .env, with the next
export TOTP_KEY="$(openssl rand -base64 32)"                       # keep it: the two-factor logins need the same
docker compose up -d
docker compose exec tracker randogeddon admins --create Admin     # then ws://localhost:38281/<session-id>
```

- The local overlay sets `ADMIN_PASSWORD_LOGIN=true` (an Administrator by password and two-factor).
- A test seed without a ROM or an installed game: YAMLs like `name: Alice` / `game: APQuest` / `APQuest: {}`.

## Building and testing

Elixir 1.20 on Erlang/OTP 29, Node's current LTS and Go; or only Docker, whose image build runs all of these but the
two marked.

```sh
(cd elixir && mix test)                         # the gateway and the tracker
(cd web && npm test)                            # the web app
(cd web && npm run test:e2e)                    # its browser tests (not in the image build)
(cd bridge && go test -race ./...)              # the bridge
python -m unittest discover -s archipelago/tests  # the Python wrappers (Linux)
docker build --target moderator .               # the avatars' check with its tests (they need its models)
cd elixir && TEST_DATABASE_URL=<url> mix test   # with the parts that need a PostgreSQL (not in the image build)
```

- **Settings** are environment variables, all with their defaults in the two `config.ex`
  (`elixir/apps/*/lib/randogeddon/*/`).
- `./scripts/audit.sh [--images <tracker> <gateway> <minecraft> <moderator>]` (default: the local build's images) looks
  up our dependencies (Go, npm, Hex, Python) and the images' system packages (reported only). Exit 0: nothing in our
  dependencies, 1: a finding, 2: a part couldn't run. Accepted findings: `osv-scanner.toml`. Run it when a dependency
  changes; a release runs it too.
- `./scripts/measure.sh [viewers] [seconds]` (WSL, the demo running): sizes, memory, CPU, answer times, the first
  screen. `--build` first also times a build and **clears BuildKit's whole cache**, every project's. Results:
  `MEASUREMENTS.md`.
- **A real tracker pack** (never in the repository): in `elixir/apps/gateway/`,
  `REAL_PACK=<its zip> mix test test/randogeddon/gateway/real_pack_test.exs` reports what the reader takes of it.
  `REAL_PACK_RUN=<folder>` also writes the copy PopTracker runs on. PopTracker itself is tested only by hand, with the
  stand-in server in `scripts/poptracker-spike/`.
- `.docs/map-preview/`: pictures of the generated map as laid out in 0.24; nothing draws them any more.

## The Elixir server (elixir/)

A Mix umbrella. Python stays only where Archipelago's own code is needed (`archipelago/`).

- `apps/core`: what both share: the database (`Repo`, the stores), the API's JSON rules (`ApiJson`) and models, the
  settings' cache (`Cached`)
- `apps/gateway`: the game host: the relay, Archipelago's processes, the session folders, the internal API
  (`INTERNAL_PORT`, `/internal`); `mix release gateway`
- `apps/tracker`: logins, the API, the live state, the web app's files, the schema; `mix release tracker`, whose
  `bin/randogeddon` starts the tracker or runs a host's command (`Cli`)

```sh
cd elixir
mix deps.get                       # as elixir/mix.lock pins them (the image: mix deps.get --check-locked)
mix compile --warnings-as-errors
mix format --check-formatted
mix credo --strict                 # a @spec on every public function, too
mix dialyzer                       # the first run makes its PLTs in priv/plts (minutes)
mix test                           # without TEST_DATABASE_URL the stores' tests are left out
# With a real PostgreSQL: a superuser's URL; each run makes a database and roles of its own and drops them
TEST_DATABASE_URL=postgresql://postgres:<password>@localhost:5432/postgres mix test
```

- The image build runs all but the stores' tests (stage `elixir-tests`); the gateway's and the tracker's images
  aren't built unless they pass.
- **Session folders** are written by Archipelago's user too, so the gateway must never follow a link there. Erlang's
  file functions can't promise that: use `SharedFolder`, a small C program (`apps/gateway/c_src/shared_folder.c`) that
  `mix compile` builds with `cc` (or `CC`) on Linux. Elsewhere it is left out, and the tests tagged `linux` and
  `shared_folder` with it.
- **The zygote** (`archipelago/zygote.py`): two per Archipelago release, which fork each game server and each logic.
  They import no APWorld; a fork adds its session's (`own_worlds.py`). Their Elixir tests need `python3` (tag
  `python`), their Python tests run in the image's `python-tests` stage.
- **A new process of Archipelago's** gets a `Confine` with its start (`confine:`): the folders it writes, what else it
  reads, its network. Without one it runs open. Its tests need Linux, those of signals and ports a kernel from 6.12 on.
- **The relay's tests** use a stand-in MultiServer and a real WebSocket client (`test/support/`) on free local ports.
- **Reading from ETS copies everything**: a session's big parts are read through `Dashboards`, without a copy.
- **The schema** is the tracker's: `apps/tracker/priv/repo/migrations`, run at its start. A released migration is
  never changed. A database from before 0.26.25 (Flyway, e.g. an old dump) is taken over; its SQL files in
  `apps/tracker/test/fixtures/flyway/` are only for that test and never changed.
- **The contract samples** (`contract/gateway/`, `contract/tracker/`): one file per API model, as on the wire. The
  Elixir tests (`contract_test.exs` in `apps/core` and `apps/tracker`) read and write them; the web app's
  (`web/src/lib/shared/contract.test.ts`) hold the browser tests' answers (`web/e2e/fixtures/`) to them. A new or
  changed model gets its sample and its place in the test, a new fixture its line in the web app's.
- **A changed dependency:** `mix deps.update <name>`, review the diff of `elixir/mix.lock`, run `./scripts/audit.sh`.
- **The version** is in `elixir/VERSION`, for everything. Mix gets it in SemVer (`0.26.2.1` is `0.26.2+1`).

## The web app

SvelteKit with TypeScript in `web/`, built as static files the tracker serves at `/`. The app's rules, texts and
themes are in `web/src/lib/shared/`, don't know the pages and are tested on their own; the pages take them from
`web/src/lib/shared.ts`. `json.ts` reads the server's answers.

```sh
cd web
npm ci                             # the packages exactly as package-lock.json has them (Node: package.json's engines)
npm run dev                        # the dev server with hot reload (its address printed)
npm run check                      # svelte-check: TypeScript and the components
npm test                           # unit tests (Vitest)
npm run test:e2e                   # browser tests (Playwright; once: npx playwright install chromium)
npm run build                      # web/build: what the tracker serves at /
```

- The image build (stage `node`) runs `npm ci`, `check`, `test` and `build`. The browser tests build and serve the app
  themselves, with made-up answers; no stack is needed.
- `npm run styles` (by itself before `dev` and `build`) writes `themes.css` and `fonts.css` into `web/static/shared/`
  from `web/src/lib/shared/themes.ts`; not in Git.
- **`WEB_DIR`** is the folder the tracker serves; without a build there pages answer 404. A new build is taken without
  a restart. `/next` leads to `/`.
- **The content policy:** the only inline scripts allowed are those in the served `index.html`, by hashes the tracker
  works out itself. So no `eval`, no WebAssembly, no `data:` or `blob:` sources (Vite's `assetsInlineLimit` stays 0),
  fonts and icons only as the app's own files.
- **Motion:** its times, curves and distances are variables in `web/static/app.css` (`--t-*`, `--ease-*`, `--shift`,
  `--pressed`), which `web/src/lib/ui/motion.ts` reads: no numbers anywhere else. What moves changes `opacity`,
  `translate` or `scale`, never the layout around it (but for a dialog that glides to a new size, `ui/resizing.ts`: only
  its own card), and comes from where it belongs (a page from below, a deeper
  view from the right, the way back from the left); leaving is quicker than arriving, and nothing waits for either. A
  page builds up once (`builds`, down to a card's rows), only what is in sight and at most 24 parts of a container; the
  same data again builds nothing up, and rows of long lists never arrive one by one. `prefers-reduced-motion` sets the
  variables to zero: everything is in its place at once. The browser tests run so; `e2e/motion.test.ts` turns the
  motion on and runs it under the content policy.
- **Caching:** `_app/immutable/` a year, everything else is revalidated.
- **Installed and offline:** `manifest.webmanifest`, `icons/` and `sw.js` (`web/static/`) keep their addresses, or
  installed apps lose their updates. The worker keeps only the app's own files, never the API.
- **The themes' fonts** are in `web/static/shared/fonts/` (with their licences), made by `scripts/fonts.py`; the
  bridge fetches them at `/fonts/<file>`.
- **A changed npm dependency:** `npm install <package>@<exact version>` (no ranges), review the `package-lock.json`
  diff, commit both, run `./scripts/audit.sh`.

## The mark

In `logo/`: `mark.svg` (the full form), `mark-small.svg` (24 px and below), `icon-maskable.svg` and `icon-square.svg`
(on the app's near black). It is never recoloured. When it changes, make again:

- `web/static/icons/`: `icon.svg` (the small form, also `web/static/favicon.svg`), `icon-192.png`, `icon-512.png` (the
  bare mark), `icon-maskable-512.png`, `apple-touch-icon.png`
- `web/src/lib/ui/Logo.svelte`, which draws the same shapes
- `logo/mark-1024.png` and `logo/randogeddon.ico` (PNG pictures: the small form at 16, 24, 32 and 48 px, the full one
  at 64 and 256 px), copied to `bridge/winres/randogeddon.ico`
- `bridge/ui/mark.svg` and `bridge/ui/mark-small.svg`

The bridge's Windows builds get the icon in the image build. Before a local one, in `bridge/`:
`go run ./winres winres/randogeddon.ico <arch> rsrc_windows_<arch>.syso` (not committed).

## Versions

- `0.<phase>.<step>` while in development: the phase as in `TODO.md`, the step its PR; a follow-up to a merged step
  gets a fourth number (`0.8.2.1`). A PR with docs only gets no version.
- A branch builds `-SNAPSHOT`, its last commit before the merge drops it, the merge is tagged `v<version>` (signed).
- **Every version's PR writes:** its section in `CHANGELOG.md` (by phase), and a short summary `## <version>` in both
  `.docs/discord/CHANGELOG.en.md` and `.docs/discord/CHANGELOG.de.md` (how: each file's head; 2000 characters at most
  with the heading). Check: `scripts/discord-changelog.sh <version> --check` (does nothing without the
  webhook's setting); a release runs it and stops on a failure.
- **A release's deploy** ([Deploying](OPERATIONS.md#deploying)) pushes its images as `<version>` and `latest` (other
  commits as `<commit>` and `edge`), publishes the bridge (`scripts/publish-bridge.sh`: Artifact Keeper at
  `BRIDGE_REGISTRY`, `randogeddon-bridge/<version>/`, with signed `SHA256SUMS`) and makes a release on the forge
  (`FORGE_URL`) and on GitHub, its mirror (before 1.0.0 pre-releases without files).
  `scripts/publish-bridge.sh <version> <image> --dry-run` shows what it would do.

## Texts and languages

The web app's texts are in `web/src/lib/shared/texts/`: a file per area with its English and its German object, listed
in `index.ts`; the pages read them by `t()`. A text with values is a function; feed lines are templates with marks
(`{sender} sent {item} to {receiver}`). The server refuses with codes, worded in `problems.ts`; the mails' words are
the server's.

- **A new text:** its English, then its German words (svelte-check stops before). `texts.test.ts` checks values and
  marks.
- **A new language:** its code in `language.ts`, an object per area, its entry in `texts/index.ts`.

## API

All under `/api`, JSON; without a login 401, for someone else's session 403. `GET /healthz` is open. Every route, with
who may use it, is in `elixir/apps/tracker/lib/randogeddon/tracker/router.ex`:

- **Login:** `POST /api/login` (name or address, password) answers `{"next": "code"|"setup"}` when two-factor is due:
  then `…/code`, or `…/setup` and `…/setup/confirm`. `…/link` (a CLI login), `…/oidc` (single sign-on), `…/forgot` and
  `…/reset` (`…/forgot/send` always answers 204); `POST /api/logout`
- **Sign-up:** `/api/invitations/<token>`, `/api/signup`, `/api/email/confirm`
- **Account:** `/api/me`, `/api/account` (`…/2fa/…`, `…/bridge-keys`, `…/avatar`, one `PUT` per setting)
- **Avatars:** answers that name people have the picture's hash (`avatar`): `/api/avatars/<hash>`, on a share link
  `/api/watch/<token>/avatars/<hash>` (its players' only)
- **Sessions:** `/api/sessions`; per session `…/state`, `…/stream` (SSE), `…/player/<slot>`, `…/connection`,
  `…/files`, `…/archive`, `…/replay`
  - long lists by ranges (`from`, `count` ≤ 200, `q`; answered with the `total`): `…/events?slots=&kind=` (newest
    first), `…/player/<slot>/checks?list=available|missing`, `…/player/<slot>/items?list=sent|received`
  - the tracker pack: `…/player/<slot>/pack`, `…/pack/maps/<n>`, `…/pack/items/<n>`, `…/pack/logic` (kept a second per
    slot: ask every few seconds at most)
  - `…/spoiler/…`: `…/log?from=&count=` (≤ 400), `…/search?q=` (one at a time per user)
- **Managing:** `/api/manage`, `/api/sessions/new`, `POST /api/sessions`; per session `…/manage/…`, `…/people`,
  `…/support`, `…/watchers`, `…/share`; Administrators `/api/admin/…`
- **Share link** (no login): `/api/watch/<token>/…` with `state`, `stream`, `player/<slot>` with its `pack`, and the
  ranges
- **Bridge** (outside `/api`): `/bridge/…` with a key (`Authorization: Bearer`); its builds, open:
  `GET /downloads/bridge`, `…/<file>`
