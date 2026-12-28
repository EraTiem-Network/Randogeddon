# Randogeddon To-Do List

What's open and planned, phase by phase; items within a phase roughly in implementation order. The finished
phases (1 to 24) are in [DONE.md](DONE.md).
`Open:` marks decisions that are not made yet.

## Conventions

- **Addresses:** the app runs at `randogeddon.eratiem.net`; each session's game server at
  `<session-id>.randogeddon.eratiem.net:443` (TLS, `wss://`).
    - TLS only: current clients connect over `wss://` (Launcher-based clients retry with it, and
      Archipelago.MultiClient.Net, used by many modded games, tries it first since April 2023). Older or unmaintained
      mods may only speak `ws://`, so every game of a session is tested with its real client before session day; for
      those, the Randogeddon Bridge (Phase 12) gives them a `ws://localhost` address.
- **Backups:** of the whole VM/container through Proxmox Backup Server (database, saves, seeds, state).
- **Generated passwords** (logins, room and slot passwords, ...): at least 32 characters, with lower- and upper-case
  letters, digits and symbols, from a cryptographically secure random source.
    - Passwords players type into game clients use only symbols every client accepts and that don't break config
      files: printable ASCII, no spaces, quotes or backslashes. Some games only offer an in-game text field without
      copy and paste.

## Phase 26: Rewrite the Server (planned)

*The user, 2026-12-18: "Phase 27: Rewrite Server -> Simmilar or better performance than Kotlin Native" (the phase
that was 27 is 28 now), then "it makes more sense to switch 26 and 27, because of build times and resources needed to
build the app": first, before what Phase 24 left (Phase 27 now). Done points move to [DONE.md](DONE.md).*

- [ ] **The server rewritten**, with similar or better performance than today's Kotlin native images (GraalVM): to
  plan with the user first: which parts (the tracker, the gateway, both), in what language and framework, how the
  performance is measured against today's (`scripts/measure.sh`, `.docs/MEASUREMENTS.md`: memory, CPU, answer
  times, start), and what becomes of `shared/`'s Kotlin, which the web app takes through `shared-js`. Phase 25's
  decision "the tracker and the gateway stay Kotlin, as GraalVM native images" (the user's point 2 of 2026-12-15:
  "If these native images build way easier we keep them for now") held until this phase

  - [ ] **The gateway first** (the user's choice of 2026-12-18, "Gateway first"): the new gateway runs beside the
    Kotlin one with the same API and database and replaces it only after measuring at least as well; then the
    tracker. Before it, 0.25.11 measured again (`MEASUREMENTS.md`'s numbers are from 0.18.4)
  - [ ] The language and its tools, narrowed to Go, Elixir and Python (the user, 2026-12-18: "let's reduce it to Go,
    Elixir and Python"; C# with Native AOT, TypeScript, Rust, Zig and C++ dropped), then decided after their pros
    and cons (the user: "So this drops it down to python for archipelago and a wrapper for is to use it directly"):
    - the gateway in Python, a wrapper that uses Archipelago's own code directly; the sessions' servers rather in
      one process than one each, if one session's crash can be kept from the others (the user: "2 would be nice,
      but can we catch crashes of sessions, so not everything crashes?")
      Decided on 2026-12-18 (the user: "The Python os.fork sounds very good idea"): the gateway loads Archipelago
      and its worlds once and forks a process per session (`os.fork`, `gc.freeze()` first), so the worlds are
      shared in memory and a crash, a freeze or running out of memory stays in its session; the saving against
      today's ~330 MB per session to be measured
      The gateway's plan (2026-12-19, after a survey of the Kotlin gateway): a coordinator (asyncio, today's gateway
      user, holding the secrets, the database, the relay on 38281 and the internal API on 8001, and everything shared
      between sessions) and a zygote per Archipelago release (started fresh as `archipelago` without secrets,
      Archipelago and its worlds imported once, the forks made from it). Decided by the user: the tools "aiohttp set"
      (aiohttp, asyncpg, pydantic, uv with hashed locks, pytest, mypy --strict, an environment of its own apart from
      Archipelago's); "Beside, in steps": built in `gateway-py/` over several versions, each part with its tests
      (foundation; files and processes; game servers; the relay; generation and seeds; apworlds, icons and packs;
      logic; PopTracker; Minecraft), live keeping the Kotlin gateway until a last version switches the image after
      measuring and a test on live. What the zygotes fork (the user, after what a zygote is was explained: "game
      servers and logic, because all sessions run the logic, when live"): the game servers (one zygote per release)
      and the logic processes (a second zygote per release, with the generation's `PYTHONHASHSEED=0`); generation,
      spoiler runs and the helper scripts start as today
      **Changed on 2026-12-19** (the user, asked why the gateway was being rewritten in Python: "Python wrapper, rest
      Elixir", "the wrapper was in my thinking ... meant for accessing internal functions in archipelago ... Only
      when and if needed, but we can have a prepared wrapper if not already needed"): the gateway's main part (the
      coordinator: the relay on 38281, the internal API, the database, supervising the zygotes and processes,
      generation, packs, PopTracker, Minecraft) in **Elixir**, like the tracker; Python only where Archipelago's own
      code is needed: the zygotes (game servers, logic) and the existing scripts (`serve.py`, `logic_run.py`,
      generation, `list_games.py`, `pack_sprites.py`), a new entry point only when the gateway needs more of
      Archipelago's internals. The Python foundation (PR #85, closed unmerged; branch
      `phase/twentysix-0.26.2-python` kept for reference) is dropped but for its contract samples; 0.26.2 starts
      again as the Elixir gateway's foundation (the user: "yes, close it and start the Elixir foundation"). The
      steps stay: foundation (0.26.2); files and processes; game servers with the zygotes; the relay; generation
      and seeds; apworlds, icons and packs; logic; PopTracker; Minecraft; the switch
      **The shared folders (0.26.3)**: Erlang's file API can't open a file without following a symbolic link (no
      `openat`, no `O_NOFOLLOW`), which the Kotlin gateway's `SharedFolder` does in the folders Archipelago's user
      writes into. Asked how (acting as that user, a small C helper, check-then-open, a NIF), the user chose "Small C
      helper" (2026-12-19): a C program run as a Port, with the same system calls as today
      **Before the switch (found in 0.26.4)**: a zygote's game servers outlive a zygote that ends (on purpose: one
      crash doesn't end every session), so an orphan's parent becomes PID 1; the Elixir gateway's image needs an init
      that reaps them (tini, or the gateway as a subreaper), or they stay as zombies. And the image copies
      `archipelago/zygote.py` beside `serve.py`
      **The relay's frame limit (0.26.5)**: Bandit bounds a client's unpacked compressed message only by its wire
      limit times its inflate ratio. Asked (64 KiB × 16, 256 KiB × 4, 1 MiB × 25, no compression), the user chose
      "1 MiB × 25 (Bandit default)" (2026-12-20): Kotlin's 1 MiB for every client message on the wire, compression
      kept; a compressed message may unpack to about 25 MiB before the 1 MiB check closes it (1009)
      **The switch (0.26.11)**: asked how the image changes (two steps with both images side by side, the switch at
      once, or one image carrying both), the user chose the switch at once (2026-12-20: "2 and compare to a previous
      image with kotlin, because we did not change anything there for multiple versions now"): 0.26.11 wires the
      Elixir gateway (`Sessions.kt`, `SessionEvents.kt`, the start in `Application.kt`) and the gateway image becomes
      the Elixir one; measured against the Kotlin gateway image of 0.26.10 (its Kotlin unchanged since 0.26.1); live
      only on the user's word, rollback by switching back to 0.26.10
      The gateway's base (0.26.11): the Elixir release is built on `elixir:slim` (Debian 13, glibc 2.41), the gateway
      ran on `python:3.12-slim-bookworm` (Debian 12, glibc 2.36); asked (the gateway on Debian 13, Erlang built on
      Debian 12, a release without its runtime), the user chose "Gateway on Debian 13" (2026-12-20): the archipelago
      and gateway stages on `python:3.12-slim`, a moving tag
      The comparison (the user, 2026-12-20: "compare the 2 builds locally one by one and present/save results"): the
      Kotlin gateway of 0.26.10 and the Elixir gateway of 0.26.11 measured locally one after the other (never both at
      once), with `scripts/measure.sh` as for the baseline of 0.26.1: build time, the gateway's memory idle and with
      sessions, the API's answers, start time; the results shown to the user and saved in `.docs/MEASUREMENTS.md`
      **The image's size (next version, 0.26.12)**: the Elixir gateway image is 1024 MB, 0.26.10's 781 MB; the gateway
      itself got smaller (81 MB, the native one 97 MB), but on Debian 13 `libsdl2-2.0-0` (sdl2-compat over SDL3)
      depends on `libgbm1`, which brings Mesa's drivers (`libllvm19` 127 MB, `mesa-libgallium` 42 MB, `libz3-4` 27
      MB): the PopTracker's SDL layer is 232 MB (Debian 12: 25 MB), though it runs with `SDL_VIDEODRIVER=dummy`. The
      user, 2026-12-21: "yes, add the libgbm1 placeholder as TODO for next version": an empty placeholder package
      for `libgbm1` in the gateway image so Mesa and LLVM aren't installed (about 200 MB less); checked by the build's
      `poptracker --version` and a PopTracker run against a real pack in the image
      Started on 2026-12-21 (the user: "start 0.26.12"). An empty placeholder isn't enough: Debian 13's SDL2
      (2.32, not sdl2-compat) links `libgbm.so.1` itself, so PopTracker doesn't start without it. Instead Debian's
      own `libgbm1` is taken apart and built again in the image without its backend (`gbm/dri_gbm.so`, which only a
      screen would load) and without its dependency on `mesa-libgallium` (version `+randogeddon1`); `libgbm.so.1`
      itself only needs libdrm, expat and libc. The build checks that no Mesa, LLVM or z3 package came in
    - the rest (the tracker) in Go or Elixir, decided by a shootout of both (the user: "a shoot off for go and
      elixir, because it's rly hard for me to decide"): nothing built, a written why and why not of each (the user:
      "nothing to build I want a why use or not to use, because I kind of lean to elixir, but not sure yet"); the
      shootout before the gateway (the user's choice, "Shootout first")
      Decided on 2026-12-18 after the written comparison (the user: "Let's go Elixir"): **the tracker in
      Elixir** (Phoenix without LiveView, Ecto, a process per session, PubSub for the streams, supervisors). What
      it gives up and needs: static types (more tests and review), a C compiler in the image for Argon2, a remote
      shell into live that stays look-only
      **The tracker's steps** (the user, 2026-12-21: "start 0.26.14"; asked, "These steps"): built beside the
      Kotlin tracker (`server/`) as the gateway was, one version each (some may take two): the foundation (0.26.14:
      Phoenix without LiveView as the umbrella's `tracker` app, every setting of `TrackerConfig.kt` with its
      default, the database's start with its migrations, the health route, the web app's files); accounts and login
      (passwords, two-factor, single sign-on, password resets, mail, limits); admin and sessions with the gateway's
      client; the live state (`TrackerService.kt`, `SessionState.kt`, `LiveSessions.kt`, the streams); spoilers,
      packs, logic, Blocked; the remaining routes and the CLI; the switch, measured against the Kotlin tracker. Live
      keeps the Kotlin tracker until the switch
      **The schema's migrations** (asked: the same Flyway SQL with Flyway's table, or Ecto migrations; the user chose
      "Ecto migrations", 2026-12-21): the Elixir tracker owns the schema with Ecto migrations, numbered as Flyway's
      (1 to 31 today), a new database made by them; a database Flyway made is handed over once (Flyway's history at
      31 and no Ecto table: the Ecto migrations up to 31 marked as run). After the switch the Kotlin tracker can't
      migrate the database any more (a rollback to it only while the schema is unchanged since). Until the switch the
      Kotlin tracker's Flyway still owns live's schema: a schema change meanwhile is written both ways (a Flyway file
      and its Ecto migration). `scripts/deploy.sh` reads the schema's version from `flyway_schema_history`: changed at
      the switch
      **Accounts and login (0.26.15)** (the user, 2026-12-21: "start 0.26.15"; asked which libraries, "Req +
      eqrcode"): Argon2id by `argon2_elixir` (a C NIF: today's stored hashes verify), single sign-on's HTTP by Req,
      the two-factor setup's QR code by `eqrcode` (SVG); the ID tokens' signatures and the mail's SMTP with Erlang's
      own `:public_key` and `:ssl`, as Kotlin does them by hand
      Two versions (about 4,500 Kotlin lines): 0.26.15 the accounts' stores (`AccountStores.kt`) and services
      (`account/`), 0.26.16 the login and account routes with their guards (`LoginRoutes.kt`, `AccountRoutes.kt`,
      `LoginGuards.kt`, the request guards of `Installs.kt`)
      0.26.16 started on 2026-12-21 (the user: "start 0.26.16"): besides those, `PasswordResetRoutes.kt`, the bridge
      keys' routes of `BridgeRoutes.kt`, `Hardening.kt`, `CrossSite.kt`, `Proxies.kt`, `Refusals.kt`, the rate
      limits and the problems' texts; contract samples of the tracker's API in `contract/tracker/`
      **Admin and sessions (0.26.17)** (the user, 2026-12-21: "start 0.26.17"): the part that needs no live state:
      the gateway's client (`GameServerClient.kt`), the session stores the core lacks (`SessionStores.kt`: roles,
      share links, cheat log, snapshots, slot passwords), the session roles in the login (`roleIn`, `maySee`, what an
      account manages), `SessionPeople.kt`, `SessionRoleRoutes.kt`, the limits and share links; the session admin
      that drives live sessions (`SessionAdmin.kt`, `SessionLifecycle.kt`, `AdminRoutes.kt`, the runs, cheats) with
      the live state after it
      **0.26.17.1** (the user, 2026-12-22, after 0.26.17's publish stopped at the audit: "0.26.17.1 with the fix"):
      docutils 0.23.1, Pillow's ImageMath advisory ignored until a fix; v0.26.17 stays a tag without images
      **The live state** (the user, 2026-12-22: "start work on 0.26.18"): in three versions, each needing the one
      before: 0.26.18 a session's state and its tracker connection (`state/Model.kt`, `state/SessionState.kt`,
      `ap/TrackerService.kt`: the Archipelago websocket client, the events and snapshots kept), 0.26.19 the live
      sessions (`LiveSessions.kt` in place of 0.26.17's `Directory`, the streams, the watch routes), 0.26.20 the
      session admin (`SessionAdmin.kt`, `SessionLifecycle.kt`, `AdminRoutes.kt`' session routes, the runs, cheats)
      **0.26.18.1** (2026-12-22, 0.26.18's publish stopped at the audit: Plug 1.20.6): Plug 1.21.0, done as 0.26.17.1;
      v0.26.18 stays a tag without images
      **0.26.19** (the user, 2026-12-23: "and next version please"): the live sessions (`LiveSessions.kt` in place of
      0.26.17's `Directory`, a tracker per running session, sleep and snapshots), `Archives.kt`, the streams
      (`Streams.kt`) and the watch routes (`WatchRoutes.kt`)
      **0.26.19.1** (a player's screenshot; the user, 2026-12-23: "yes, build the fix as 0.26.19.1"): the relay
      compresses toward MultiServer again, before the session admin (0.26.20)
      **0.26.20** (the user, 2026-12-24: "start 0.26.20"): the session admin without the cheats: `SessionAdmin.kt`,
      `SessionLifecycle.kt`, the new session (`PlayerYamls.kt`), `SessionList`, `SlotRenewals.kt`, the runs,
      `AdminRoutes.kt` and the new session's routes, the clean-ups that wait for the live sessions. The cheats and
      support (`Cheats.kt`, `Support.kt`) read the spoiler log, so they come after it: **0.26.21** the spoiler log's
      reader (`Spoilers.kt`) with the cheats and support
      **0.26.21** (the user, 2026-12-24: "start 0.26.21"): `Spoilers.kt` with the spoiler routes of `PastRoutes.kt`,
      `Cheats.kt` and `Support.kt` with their routes. After it, first the full demo with the Elixir tracker, so what
      only stand-ins have answered so far is seen before the switch
      **0.26.22** (the user, 2026-12-25: "back go on now"): that full demo with the Elixir tracker, in a test image
      built from the released one, and the fixes it brings
      In it too, as the demo showed the dashboard incomplete without them: the long lists by ranges
      (`RangeRoutes.kt`), which logic counts a slot's available checks (`AvailableByRoutes.kt`), the connection with
      its slots' passwords, a slot's files (`SlotDownloads.kt`). Left after it: Blocked, the packs' maps and logic
      views, the games' icons, the bridge's other routes; then the CLI and the gateway's database role; the switch
      **0.26.23** (the user, 2026-12-26: "start 0.26.23"): the Blocked check (`BlockedRoutes.kt`, `FullBlocked.kt`),
      the packs' maps, items and logic views (`TrackerPackRoutes.kt`, `PackLogics.kt`, `TrackerPacks.kt`), the games'
      icons (`GameIconRoutes.kt`, `GameIcons.kt`), and a demo with the Elixir tracker compared with Kotlin again
      Left after it: `/bridge/info`, the CLI and the gateway's database role; then the switch
      **The rest of the migration** (the user, 2026-12-26: "what is missing for migration to finish?", "so this is in
      planned versions then?", and to this split: "yes, start 0.26.24"):
      0.26.24, the missing parts, is done (DONE.md).
      0.26.25, the switch's image and its rehearsal on a copy of live's data, is done (DONE.md).
      The switch on live (the user, 2026-12-27: "yes, switch live to 0.26.25") is done.
      **`shared/` to TypeScript** (below), 0.26.26 to 0.26.30, before the clean-up
      **0.26.31, the clean-up**, once live has run well on the Elixir tracker: the Kotlin tracker, gateway and
      `database/`, the native build, `shared/`, `shared-js/` and Gradle go. To be moved before: the gateway's and
      Minecraft's start scripts (`gateway/*.sh`), the SQL migrations and the two `application.yaml` Elixir's tests
      read; `scripts/` (audit, demo, deploy, fonts), the image and the documents without Gradle. Then Phase 26 into
      `main`
  - [ ] Base images by a moving tag alone (the user, 2026-12-20: "you still know I want :latest or better :stable,
    :latest-stable, or simmilar for images?"; asked tag plus digest or tag alone: "Moving tag alone"): no
    `@sha256:` digests and no exact or dated tags in the FROM lines. The Elixir stage takes it from 0.26.2 on
    (`elixir:slim`); the other lines (GraalVM, Go, Node, Debian, Python, Temurin) and `scripts/base-images.sh`, which
    keeps their digests, in a version of their own
    **0.26.13** (the user, 2026-12-21, asked what comes next: "Small points first"): the other base images on
    moving tags and `scripts/base-images.sh`, the gateway's first database connections refused with 28P01 at start
    (seen in 0.26.11 and 0.26.12), and the contract samples for `SessionServers`, `SlotFiles` and `CommandRequest`;
    the Elixir tracker's foundation after it, in 0.26.14. Before it, Phase 26 so far merged into `main` without a
    version of its own (the user: "let's also do a small merge on main for this (so github is being updated)"),
    PR #100; `phase/twentysix` goes on
  - [ ] **The minecraft image named for what it is** (the user, 2026-12-20, after asking what it is: "adjust the name
    for minecraft-dig-<mc-version>-archipelago"): `minecraft-dig-1.19.4-archipelago` in the registry
    (`randogeddon-minecraft-dig-1.19.4-archipelago` built locally), in 0.26.6; the compose service stays `minecraft`.
    `scripts/deploy.sh` takes each version's name from its compose file, so a switch or rollback to a version
    before 0.26.6 still finds its image as `minecraft`; a new Minecraft version is a new name
  - [ ] **`shared/` becomes TypeScript in the web app, before Phase 26 closes** (the user, 2026-12-27, shown three
    ways: keep it for the clean-up and move it in a phase of its own, move it before Phase 26 closes, keep it for
    good: "2"). Only the web app still takes it (texts, models, themes, layouts), all through `web/src/lib/shared.ts`:
    each version moves an area behind that file, the pages stay as they are. While both exist, tests compare the
    TypeScript's answers with the Kotlin library's on the same inputs; the Kotlin tests are ported with their area.
    `shared/` itself stays whole until the clean-up (the Kotlin servers' tests need it)
    - 0.26.26, the texts, the themes and fonts with their CSS and the version, is done (DONE.md)
    - 0.26.27, the login, the account, Home, the routes, the Administrators' sections with their models, is done
      (DONE.md)
    - 0.26.28, a session's dashboard and Watch page, the feed, the windowed lists, the watchers, the spoiler log, is done
      (DONE.md)
    - 0.26.28.1 (2026-12-28, 0.26.28's publish stopped at the audit: Mint 1.12.1): Mint 1.12.2, done as 0.26.18.1;
      v0.26.28 stays a tag without images
    - 0.26.29, the Session-Management panel with its actions, the cheats, a new session, is done (DONE.md)
    - [ ] 0.26.30: the maps, the item grid and the Blocked check with its picture; the web app without `shared-js`,
      its download measured against 0.26.25's (554 KB of JavaScript compressed, 369 of them the file with Kotlin's;
      both copies of the texts are in it from 0.26.26 on)
## Phase 27: What Phase 24 Left (planned)

*The user, 2026-12-15: the open points of Phase 25 moved here, unchanged ("Let's move all points for 25 open to
26"). They were gathered in Phase 25 from what Phase 24 left (the user, 2026-12-14: "let's close Phase 24 and start
with Phase 25"). Phase 27 since 2026-12-18 (the user swapped it with the server's rewrite, now Phase 26). Done points
move to [DONE.md](DONE.md).*

*Phase 25 (the new web app) closed on 2026-12-18 with 0.25.11 (the user's choice of 2026-12-17, "0.25.11 fix, then
close"); of its two open points the releases through Jenkins is the first here, the old app's deletion went on to
Phase 26 (the user, 2026-12-18).*

- [ ] Releases through Jenkins, not Forgejo Actions (the user's point 3 of 2026-12-15, moved from Phase 25 on
  2026-12-17): to plan
- [ ] **What is stored in folders and what in the database** (the user, 2026-12-26: "Phase 27: go through what is stored
  on folder and what in database --> if possible everything in database"): list all of it first (`data/`: the sessions'
  seeds, saves and `room.json`, `old/`, the apworlds, the tracker packs, the game icons, the seed uploads, PopTracker's
  folder; `minecraft/`'s worlds; the tracker's state volume with the TOTP key; on 2026-12-26 live had 606 MB in
  `data/`, 450 MB of it tracker packs, and a small database), then decide with the user for each. To weigh: MultiServer,
  Generate.py, PopTracker and Forge read and write files, so theirs would be written out for a run and taken back; the
  dumps and the backup grow; the key must not lie beside what it encrypts
- [ ] orjson's ignore entries in `osv-scanner.toml` (0.25.1) end on 2027-01-31: by then look whether orjson has
  a fixed version (and Archipelago takes it), else set a new date with the user
- [ ] To look at on live or in a browser when it comes up (built and tested; each version's details are in DONE.md,
  the full notes as Phase 24 left them in its section *Not seen when Phase 24 closed*):
  - 0.24.22: the slot panel's counts with a filter
  - 0.24.21: a cheat for a location whose name ends in a space (the Elden Ring slot's 5 locations on live; whether
    the spoiler log's placements keep the end space); a cheat for locations leaving the slot offline, demo and live
  - 0.24.20: a cheat for hundreds of locations of a large game, and live; Ctrl+C after marking; a phone's touch;
    the dialogs
  - 0.24.19: the cheats' switch "available" in a browser; the picture with the words' wider room; the bridge's
    page from a running bridge and the `windows-arm64.exe`'s icon; a phone and each theme; live with a dense answer
  - 0.24.18: a full Blocked check lookup that takes minutes or reaches a limit, and a second question while one
    runs; a cheat for several items or locations in support's view, at a phone's width, with the game server
    stopping, over 500 kept checks released; a real session for both
  - 0.24.18 and 0.24.19: how the changelog's two messages look in Discord (the user's to look at); an archived post
  - 0.24.17: checks released from the Blocked check's picture: support's view, a release that fails on the way,
    the page's real full screen, a real session
  - 0.24.16: the Blocked check's picture in the page's real full screen, a large real answer, a phone's width
  - 0.24.15: no console question with the real PopTracker; the reports of the slot whose PopTracker hung
  - 0.24.14: a player's real text client; the Blocked check's picture at a phone's width, as Support, on a large
    real session
  - 0.24.13: a lookup as Support and as a Session-Manager, with the game server asleep, with a lock slot, on a
    large real session, at a phone's width; the risen map of a real large slot; on live the lookup's time and one
    slot's PopTracker "Ping timeout"
  - 0.24.12: the memory's headroom when more slots are played at once; the switch as someone who may not change it
    and through the tracker's restart; day theme, touch, a Mac's Command; a locked slot's Pack logic view; the
    three views over the window; their click into empty space; the generated map of several hundred regions
  - The windowed lists (0.24.12, pull request #55): loading while scrolling far, the bar, new events on top keeping
    the place, the keys, the spoiler's and the logs' lists, day and dark, a phone's width, the logs' search
  - 0.24.11: a real pack on a slot of its own game; a pack whose Lua makes its grid's items; the grid in the day
    theme, on touch, in full screen, below a large map; the pack list's item counts; a locked slot; and the rest
  - 0.24.10: with a player awake, a locked slot's key found and no PopTracker for the slots still locked; the
    fitted map over the window, full screen, phone, touch, day; the tracker's integration tests (compiled, not run)
  - 0.24.9: the six pack slots' counts and the map mark when someone plays; a real pack on a built server; more
    slots with a pack than the limit; several sessions awake; light theme, phone width, the warning's pill
  - 0.24.8: the pack's own logic while a slot is played (its colours, the switch, Follow, the gateway's log and
    memory); light theme, phone width, touch, full screen, the dropdown with some hundred maps
  - 0.24.7: a game icon's real upload through the file picker, then the chip, the feed's line, a locked slot's
    icon, replace and remove (the user's to do: an upload shows to the players)
  - 0.24.4: the finishable pill on the real canvas, and the logic's answer against a real seed
  - 0.24.3: the map's lock panel of several items, a merged box's clusters on hover, touch, light, phone width
  - 0.23.11: the save's new wording in English; a server that gives up after five crashes

- [ ] The user asked on 2026-12-06 (a side question) whether the running session's whole history is kept, to
      animate a run-through at its end. Found on live (read only): the database has every event since its first
      start (some 35,000, each with its time; no hints), nothing is pruned while the session exists, but the
      events are deleted with the session and a finished session's archive keeps the last 200 only, the session
      isn't marked to be kept, and the tracker has no way yet to read the whole history from the database (the
      open point on the events route below). Nothing was asked to be built; before that session ends: keep it,
      or export its events
- [ ] The live feed serves the whole session's feed (*the user, 2026-12-14: "events route??? live feed? - if yes,
  then it should serve the whole sessions feed --> then phase 25"*): the events route serves what the tracker keeps
  in memory (the last 500 events per session, `MAX_EVENTS`; the archive's 200 for a finished one), while all of
  them are in `session_events`; the older ones are to be read from the database
- [ ] 0.24.12, to fix (known and left in Phase 24): in the generated map a text selection can't be started with
      the mouse inside the map (its presses are taken, so that a click there doesn't scroll the panel). Known and
      left with it: a map with few regions that lead nowhere gets a little larger than before (the sample with
      branches: 5 % more area, narrower and taller); the hovered panel gets its outline even when it has no
      connections; nothing is saved by choosing ours for a slot (its PopTracker runs on). *The user, 2026-12-15:
      "there will be more map changes"*: it waits for the coming map changes
- [ ] 0.24.11, known and left, to look at again (*the user, 2026-12-14: "never saw that problem - phase 25
      relook"*): the grid lies under the map in the panel, and the wheel over the map zooms the map,
      so the panel is scrolled beside the map or by its bar (as since 0.24.10 for what lies under the map); an
      item's picture is shown as PopTracker names it, so an image a pack's Lua builds a path for at run time has
      a picture only if that path is written out somewhere in its Lua; a composed colour effect isn't cut off at
      white between two effects as PopTracker does (differs only for a brightness above 1 followed by another)
- [ ] Found while building 0.24.4, left alone: the share link's page never learns whether the logic runs, so its
      available pill (and now the finishable one) always shows as current; a slot's panel doesn't take the kept
      available checks after a tracker restart as the dashboard does (empty until the logic's next answer)
- [ ] The Blocked check, left open by 0.24.16 to 0.24.18 (in DONE.md):
  - 0.24.18, not built: a way to stop a full lookup once asked; the gateway's wait at its lock has no limit; a
    tracker that reconnects to the gateway ends a running full lookup without an answer
  - 0.24.18, to think about: a chain whose checks are shared a lot (seen in the demo: a score check waiting for 18
    items) draws many long lines across boxes in between; a kept box lights its ways, which is how to read it
  - 0.24.17, to think about: the boxes on a kept check's way stand out too, though only the kept ones (the accent
    edge) are released; the question names them
  - 0.24.16: read as the picture getting the map's size steps; if the user meant more by "not fit in frame" (such
    as never shown scaled down), that is still open
- [ ] 0.24.13's lookup works out the whole tree (every way, six items and six places a check, eight deep) although
  the panel shows the short chain first: 0.3 to 8.3 seconds on the live session, 7.7 seconds once in the demo, and
  the session's other logic questions wait that long. Working out the short chain first and the rest only for
  "show every way" would make the usual lookup quick
- [ ] 0.24.21, to decide: whether a release from the panel should leave the slot offline too (it still shows it
  online the same way, as a cheat for locations did before 0.24.21)
- [ ] 0.24.20, noticed while testing, not changed: a selection in one part of a page stays marked while another is
  made in a different part (each part has its own selection)
- [ ] Found while building 0.24.8 to 0.24.10 and left as it is, or taken as a default for the user to change (in
  DONE.md):
  - 0.24.8: a check of a hidden section that has no level of the pack's isn't hidden (`PackLogics.kt` takes the
    level first); a status text is held to one line and may be cut at narrow widths
  - 0.24.9: while our logic hasn't counted a slot yet (or gave a count without its list, an old gateway's answer),
    the pack's count has only the checks the pack judges; a person's total is greyed as soon as one of their pack
    slots is on its last known count, and green with one live pack slot even where our logic doesn't run; in the
    panel our logic's list was always green, also while the logic doesn't run (as before); the hover note of a
    last known count names the sleeping game server also where the gateway just didn't answer
  - 0.24.9, my defaults, told to the user on 2026-12-04, theirs to change: available by the pack is *reachable*
    alone (sequence break and inspect don't count; the panel doesn't list those apart); a check the pack has no
    place for, or hides, is judged by our logic; eight PopTrackers at once; the goal's flag stays our logic; the
    map mark is a folded map I drew (four candidates rendered, picked by me, shown to the user in the demo's
    screenshot)
  - 0.24.10, my addition, told to the user, theirs to undo: a locked slot's game map doesn't show the pack's logic
    until its key is found
- [ ] 0.24.11's changelog says a pack with 19 MB of item images makes two sheets of 4.5 MB together: on live each
      of the twelve packs has one sheet (150 KB to 2.8 MB, the largest for the pack that was meant). Find out
      where the two came from (another variant, or a measurement before the images were made smaller) and correct
      the sentence in the next version's changelog notes

- [ ] **Available checks behind a locked door** (the user, 2026-12-06: "we have a problem with available checks:
  If I search for the skyview temple small key from SSHD slot in blocked checks it shows that the bomb bag is
  needed. But why is every grass patch behind the door shown as available/reachable?"). Found (read on the
  running server, 2026-12-06): the slot has no tracker pack, so the count is the session's logic, which asks the
  game's apworld; that apworld lists every grass patch of a dungeon in the dungeon's first room (Skyview Temple:
  about 650 patches, none in the rooms behind its key doors; Earth Temple: 141 of 141), each with the rule "sword
  or beetle or bombs or bow or whip". The key doors are rules of the rooms' exits, which the grass never passes.
  Nothing of ours is wrong; the apworld's generator believes the same. Open, the user's to decide: report it to
  the apworld's author; whether we should do anything about such a world on our side
- [ ] **Creating a session together on the website** (the user on 2026-12-06: "New session creation -> Create a
  session with name and invite users (existing or real invite to randogeddon) they can then choose a game and
  create the yaml on the website. So we need saved settings for every slot until the session is generated (which
  means they should be editable until then). Session Managers can play too if he/she wants, but also can only
  manage without slots. And they can remove and edit slots of other users. Users can "lock in" there settings. And
  when everyone has logged in their current created slots, the generate button can be pushed, if all other
  settings (hint, locks, whatever we had as conditions before) are set too."):
  - a session is created with a name, and people are invited to it: existing accounts, or a real invitation to
    Randogeddon for someone who has none yet
  - each invited person chooses a game and makes its YAML on the website; every slot's settings are saved and
    stay editable until the session is generated
  - a Session-Manager may play too (slots of their own) or only manage without a slot, and can remove and edit
    other people's slots
  - a person can "lock in" their settings; once everyone has locked in the slots they made, and the session's
    other settings are set (hints, locks, the conditions there were before), Generate can be pressed
- [ ] **An animation when a game was unlocked** (the user on 2026-12-06: "Animation when a game got unlocked the
  next time you enter the randogeddon page or if you're already on. Maybe even with a fancy unlock sound."): shown
  at once to someone who has the page open, else the next time they come to it; perhaps with an unlock sound
- [ ] **The same for completed and released slots** (the user on 2026-12-06: "same as before, but for
  completed/released slots"): an animation (and perhaps a sound) when a slot reached its goal or was released, at
  once or at the next visit
- [ ] How the available checks are worked out, looked at again: they should be more precise than they are now
      (asked for on 2026-11-23)
    - The user on 2026-12-02: "it seams like we're showing checks on the side that are now available. Can we
      take a look @ how pop tracker is doing that?" Looked at that day from PopTracker's pack and auto-tracking
      docs: its packs carry the game's logic written again by hand as rules per location and section (lists of
      item codes, Lua functions, references to other locations), and it knows more states than reachable or not:
      reachable only by a glitch or sequence break (yellow), visible but not collectable (blue), a place with
      only some of its checks reachable (orange). Ours asks the APWorld's own rules, so it has two states and
      no pack to write. Open: what the user saw that looked wrong or missing, and which of PopTracker's ideas
      to take (asked)
- [ ] Sent and received as two values each, all and progression, as the checks have them, with matching symbols;
      in the Overview's panel of the items transported too (asked for on 2026-11-23; can be one pull request)
- [ ] The spoiler page's *Everything*: whether a check is checked (asked for on 2026-11-23; the placements carry a
      mark since 0.23.2.8: to look at with the user what is missing), and for a World Key which slot it opens
- [ ] The map still spread out where a slot has very many regions (seen on live on 2026-12-01 with 0.24.3, a slot
      of about 850 regions): its branches stand closer than before, but the map is still several screens wide
      and tall, with long chains of one-location regions a full column each and empty room under them. The
      boxes' and gaps' own measures were not what the user chose that day; to ask again if it is still too much
- [ ] The dashboard's players (asked for on 2026-11-23):
    - [ ] Sorting by: the player's name, the slot's name, progression of the player, progression of the slot,
          last activity
    - [ ] A button with which someone pins themselves to the top
- [ ] Avatars (asked for on 2026-11-23): for slots and games, and for users
- [ ] World Locks packed as a sealed `.apworld` in the image's `worlds/` (the owner on 2026-12-01: "Pack it as a .apworld
      in worlds/ as its own step after the form (round 3)"): `kotlin.Dockerfile` zips `apworlds/world_locks/` into
      `worlds/world_locks.apworld`; the seeds' bundled hash (`bundledWorldLocks`) must read the zip's entries by the same
      relative paths (without the top-level folder) so that it stays the same for every seed already made, and a running
      World Locks session must be tried after the deploy. The Dockerfile step and Archipelago loading it can't be tried
      in the sandbox
- [ ] What Archipelago's processes reach on the network, with the per-session users below (the user on
      2026-11-23): code of an uploaded APWorld can still open connections to the internet, the database's port
      and the tracker (0.23.4's D23, 0.23.6's S13, 0.23.7's C17 and C18); the gateway's internal API bound to
      one address
- [ ] Left by the review for later: a game's part of the spoiler log that the views don't read is only in its
      text; the content policy still allows inline styles (to drop once a browser shows Compose adds none);
      the tracker's refresh reads `sessions` four times (D19); a notice when the nightly dump fails beyond the
      deploy's line; read-only roots for the gateway and the minecraft service; `FAIL_ON_PROJECT_REPOS`; a test
      of the command line's `admins --grant` and `--reset-2fa` ending an account's logins
- [ ] One user per session for Archipelago's processes (left by the gateway's review, 0.23.2.1; the user on
      2026-11-23: later): they share one user, so a world's code can read and change another session's files and
      read another game server's memory. A redesign of the directories, with the existing sessions' moved
- [ ] PopTracker packs, uploaded and used where a game has one (the user on 2026-12-02: "could we just upload pop
      tracker packs and integrate them if they're available?"). Looked at that day (PopTracker's docs, one real
      pack, Universal Tracker's map docs). A pack holds the game's map images, each location's place on them
      (`maps/maps.json`, `locations/*.json`: map, x, y, sections) and, by convention, a Lua table from Archipelago's
      location IDs to its sections (`scripts/autotracking/location_mapping.lua`); its logic is rules and Lua of its
      own. Proposed, not decided: take the pack's maps and places and colour them from our own logic (as Universal
      Tracker does it: the pack's rules ignored), matching sections to locations by the pack's ID table first and
      by name second; not run the pack's Lua logic (a PopTracker runtime of our own, and a second logic that can
      disagree with the seed's). It would be the real maps of the point below. Open: whether to build it, and
      whether the pack's extra states (glitch, visible only) are wanted at all
    - The user that day: "how about not building it, but same like archipelago integrating it using a wrapper
      and never store pop tracker itself in our code?" Looked at (PopTracker's source tree, command line, build
      and licence): the pattern fits in part. The image's build could fetch PopTracker at a pinned release as it
      does Archipelago, with only a wrapper of ours in the repository. But PopTracker is a desktop program, not a
      library: no mode without its window, nothing to ask from outside which locations are reachable (its command
      line only manages packs and takes a host, slot and password to connect by itself); its logic classes pull
      in its window library (dialogs, SDL images), and its Lua `Archipelago` object hangs on its own network
      client. A wrapper would be a C++ program built against those internals, with stubs, and either one more
      connection a slot to the game server or its client replaced. And PopTracker is GPL-3.0-only (Archipelago
      is MIT): a wrapper linking it must be GPL too, a program of its own beside this project's licence, its
      source offered with the image. Reading a pack's maps and places needs none of PopTracker (they are data
      files). Proposed: maps from packs with our logic first; the wrapper only if the pack's extra states are
      wanted, tried first as a small spike (does its core build and answer without a window)
    - Decided by the user on 2026-12-02: "ok we do both, but we start with the maps. Best would be a switch in map
      view to change what should be displayed. ours or theirs. And uploads and mapping to apworld should be in
      admin management panel". So, in this order:
        - [x] The maps: built in 0.24.5 (in DONE.md)
        - [ ] The maps of 0.24.5, not seen or tried yet (the rest was looked at in the local demo with a made-up
              pack on 2026-12-02): a real pack (its Lua's file names, its ID table, its names, a variant that
              differs only by Lua conditions, an image of many megapixels and how long its decoding stalls the
              page, a WebP or GIF map); the upload through the panel's own file picker and the replace question;
              the game's choice and the variant's in the panel; a touch screen; light; phone width; the map's
              full-window and full-screen sizes; a finished session's pack map; the image's 304 on a repeat
        - [ ] The maps, left out of 0.24.5: share links show only the generated map (no switch); to add if wanted
        - [x] The pack's map fits its frame (board task "PopTracker map always fits its frame"; design by Fable,
              approved by the owner on 2026-12-04 with: the generated map gets only the frame's look, a small map
              is enlarged to fill the frame, the plain wheel always zooms): built (in DONE.md)
        - [ ] Not seen in a browser (no PostgreSQL here, and the map is drawn on the canvas, which page-look can't
              click into): the fitted pack map in the panel, over the window and in full screen; the corner bar
              (zoom, whole map, auto-fit) and the toggle remembered after a reload; the wheel's step in a real
              browser (one zoom step an event: a touchpad's many small events may feel slow or fast); a drag, a
              pinch and a double tap on a touch screen (a one-finger drag on the map moves the map, not the panel);
              the tabs joined to the frame and the tab-shaped dropdown at 400px, day and dark
        - [ ] After it: the pack's own logic, from PopTracker itself (the owner on 2026-12-03 to the board task "PopTracker
              integration": "it was planned to use a pinned poptracker version", "I don't want to 'copy' PopTrackers
              work": no runtime of our own). Decided that day: an unchanged PopTracker release, pinned, fetched at the
              image's build with its source (never in the repository; run as a program of its own, nothing of ours
              linked to it, so the project's licence stays); first a spike, then a stop to report. Wanted: sequence
              break and glitched states, inspectable (visible only), the settings' visibility, the pack's item grid;
              the pack's map shows the pack's logic first (a switch to ours), and "it would replace ours for slots
              where poptracker works" (the available checks elsewhere too). Test packs: Ship of Harkinian and the six
              looked at that day (A Link to the Past, Pokémon Crystal, Super Metroid, Banjo-Tooie, The Witness, SM64)
            - [x] The spike (2026-12-03, in the sandbox; its scripts in `scripts/poptracker-spike/`): PopTracker
                  0.36.0's Linux release (`poptracker_0-36-0_ubuntu-22-04-x86_64.tar.xz`, sha256 `497c0e18211a5326
                  f1dc82a1908865798e1271a6c0a654ba0337d1ddbf200954`; source `poptracker_0-36-0_full-source.tar.xz`,
                  sha256 `87afbdb3d29765e5a3997e886ef50a8ff5c5ec7eb41d495b07bfcd758eeb89c4`) runs without a screen
                  with SDL's dummy video driver (software renderer), needing only SDL2, SDL2_image and SDL2_ttf (Debian
                  trixie's). A Lua file of ours put before the pack's `init.lua` reads each section's `AccessibilityLevel`
                  and `AvailableChestCount` (`Tracker:FindObjectForCode`) and prints them on stdout. Ship of Harkinian
                  (961 sections): 141 reachable, 36 sequence break with nothing; 893 with every item. Connected by its
                  command line (`--ap-host --ap-slot --ap-password`, tags PopTracker/NoText/Tracker, game "") to a
                  stand-in server: the 5 checked locations cleared, 208 reachable with 40 items received. Its log names
                  every maps, locations, items and layouts file loaded, also those a pack adds later by its settings
                  (Pokémon Crystal: 13 locations files, its maps by settings): the file list for the reader
            - [ ] Found by the spike, for the steps: a section's visibility (`visibility_rules`) isn't readable from
                  Lua (only `AccessibilityLevel`, `AvailableChestCount`, `ChestCount`, `FullID`, `Highlight`); an idle
                  PopTracker draws on (about 150 MB and a fifth of a core each, its frame rate to lower in its
                  settings); it asks for pack updates on the internet (`versions_url`, the community pack list), to be
                  cut off; its autosave restores a slot's old state (a fresh home folder per run); the connection with
                  a real seed's slot data wasn't tried (the stand-in sent none: Ship of Harkinian's clear handler
                  needs it)
            - [ ] Found while looking at real packs: Ship of Harkinian's ID table is `Locations.MAPPING = {…}` (and
                  `Items.MAPPING`), which the reader of 0.24.5 doesn't know (it looks for `LOCATION_MAPPING`), so its
                  places were matched by name only; Pokémon Crystal and SM64 name their files through Lua (`..`, a
                  helper), The Witness's `game_name` isn't the game's; A Link to the Past's repository zip is 79 MB
                  (over the 64 MB limit)
            - [ ] Step 1, PopTracker in the gateway (2026-12-03; the reader's part in DONE.md): `kotlin.Dockerfile`'s
                  `poptracker` stage fetches the pinned release and its source by their checksums into
                  `/opt/poptracker/` (its `cacert.pem` removed), the gateway image adds SDL2, SDL2_image and SDL2_ttf
                  and sets `POPTRACKER`; `PopTrackers.kt` writes a pack's run copy (our `poptracker/randogeddon.lua`
                  before its `init.lua`, its sections with their visibility rules, no `versions_url`) and starts, reads,
                  caps (`POPTRACKERS_AT_ONCE`) and ends (`POPTRACKER_IDLE_MINUTES`) one PopTracker per slot as
                  Archipelago's user, at `POPTRACKER_FPS`. Tested with a stand-in program; our Lua file tried with the
                  real PopTracker 0.36.0 on Ship of Harkinian's run copy made by the gateway's code (1015 sections, their
                  levels and visibility, 6% of a core at 4 frames a second). Tried on 2026-12-03 in the image
                  built from this state (in DONE.md): the image's build, PopTracker without a screen on Debian 12's SDL
                  libraries as Archipelago's user, its requests failing without its certificate bundle (no fallback to
                  the system's). Not tried: a real pack and a real slot's game server in the image (its connection
                  without a slot password where the session's slots have one). Not used yet: step 2 calls it (where the run copy is written and made
                  readable for Archipelago's user, and the game server's address and the slot are given)
            - [ ] The user on 2026-12-03, on hearing that 0.24.7 doesn't use PopTracker for anything yet: "Oh we do not
                  use poptracker yet for available checks and map? then we should do that now too starting with map
                  throup poptracker". So step 2 is built now with the Follow toggle and the maps' dropdown (0.24.8):
                  the map first, the available checks after it
            - [x] Step 2, the map: built in 0.24.8 (in DONE.md)
            - [x] Step 2, the rest: the slot's available checks from the pack's logic, built in 0.24.9 (in
                  DONE.md; what is left to see, above)
            - [x] Step 3: the pack's item grid (its layouts and item images, with the items' states from PopTracker):
                  built in 0.24.11 (in DONE.md; what is left to see, above).
                  Asked for on 2026-12-05 ("now the pack's item grid"). Decided by the user that day: both of a pack's
                  item layouts with a switch (the compact one first: its broadcast layout, made for streams, which
                  eleven of the twelve packs on live have; "All": the item grids of its main layout), and with the
                  map: under the game's map in the Map tab, beside it when the map is over the window or in full
                  screen. Taken without asking: arranged as the pack arranges it and made smaller to fit; to look at
                  only (nothing to click); with the game server asleep the last known states, said so, as the
                  available checks; the item images made small when the pack is prepared (the gateway's Python has
                  Pillow)
                  Also taken without asking, and said to the user: the grid on a dark surface in both themes (packs
                  draw their icons for PopTracker's dark window); the last known states not dimmed (a dimmed item
                  would look like one not found), a line says so; in "All" a tab of the pack that holds a map is
                  left out; among several definitions of a layout the one with the most items; beside the large
                  map only where the layout stays readable there, else below it
- [ ] Game icons in place of the initials square (board task, 2026-12-02): built (in DONE.md). Decided by the user
      on 2026-12-02: kept in `data/gameicons/` through the gateway; besides every GameChip also the feed lines;
      4 MB and 2048×2048 at most, "larger and 'compact' it to a standard size for each view" (made 128 pixels on
      its longer side in the browser before the upload; each view draws it smaller)
    - [ ] Not seen yet (the rest was looked at in a browser on 2026-12-02, in DONE.md): an upload through the
          panel's file picker and its compaction with Skia (`compactImage` in Platform.wasmJs.kt), replace and
          remove clicked, the dark theme, the icons against a real tracker and gateway
- [ ] Game icons: the admin panel's section showed only an HTTP 500 on the live server (board task, 2026-12-03).
      Found without its logs: both native images lacked the icons' types in their reachability metadata (Ktor finds a
      serializer by reflection there; the JVM tests never noticed). Fixed and tested (in DONE.md). Still to do:
    - [ ] Deploy both images of the next release (0.24.7), then check on live as OPERATIONS.md (*Game icons*)
          says. Tried on native images in the local demo on 2026-12-03 (in DONE.md): the API end to end. Not
          the panel's section itself
    - [ ] Unchecked (no browser here): the panel showing a refusal's cause below its words (AdminGameIcons.kt)
    - [ ] Not run here (as root, which writes anyway): the gateway's report of a folder it can't write
- [ ] Maps: the games' real map images, uploaded by an Administrator, under the generated map (from Phase 22; the
      user: maybe later). Never in the repository: they are the games' own images

- [ ] **0.24.19, to decide or do by the user**: upload `logo/mark-1024.png` where wanted (the Discord server's
  icon); whether the pips' six colours should be matched exactly to Archipelago's own (they are from memory);
  whether the loading screen should show the mark too; whether very dense pictures need more than this routing
  (the rooms between columns still fill with parallel upright lines where many different checks are targets)
- [ ] Found on live on 2026-12-02, not looked into:
    - the gateway's log said "Minecraft server {…} sleeps: no player for 30 min" every three seconds for a
      while (seen at 21:36 UTC, four lines in ten seconds), not once
    - the management panel's two number fields with "∞" as their placeholder (`AdminUsers.kt`): the theme's font
      in use has no such glyph, so the canvas tries to fetch a fallback font from Google's font server, which the
      content policy refuses (as it should), again and again with a growing pause; the glyph should come from a
      font of our own or be another sign
- [ ] Lockageddon, still to try (its steps and what was tried on 2026-12-01 are in DONE.md): the handed-out item
      after a tracker restart and after a game server restart (once, not again); whether the game server's own
      item-sent packet reaches the tracker; the map's lines in a browser (the demo has no map, so on live)
- [ ] Left from 0.23.11 (2026-11-27), to look at again with Lockageddon, whether it still is a problem (*the user,
      2026-12-14: "relook with lockageddon if it still is a 'problem'"*): about a second remains between a key
      found and its slot open (the tracker looks once a second; one of six unlocks in the demo was refused once).
      Closing it means writing the unlock the moment the key arrives (the tracker's session state), not at the
      next look
- [ ] Found on 2026-11-27, not looked into: the spoiler page's header kept "connecting to the tracker…"
      while the page itself was shown (seen twice in the demo of 0.23.10)
- [ ] Hosted Minecraft Dig (reported on 2026-11-23): a connected Minecraft Dig server doesn't seem to keep its
      session's game server awake (players had to reconnect so that it wakes up); and a hosted Minecraft server
      should shut down after a number of minutes without players that an Administrator sets, 5 by default
- [ ] The map's line weights, to check on the real canvas (the owner on 2026-11-29: tune them): `TREE_LINE` 2 -> 2.5
      and `OTHER_LINE` 1.25 -> 1.5 (`MapMeasures` in `web/WorldMap.kt`), chosen from the preview pages (the pictures
      in `.docs/map-preview/` are made again with them), not on the canvas: `:webApp` can't be built where this was
      done (the Wasm dependencies aren't in the offline cache). Left: build `:webApp`, look at a slot's map with
      several branches in light, dark and at phone width, and tune the two if the thin lines are still too pale
- [ ] Left from Phase 23 (closed on 2026-11-28 with 0.23.11; the user: what was still open of it goes here).
      To try on the live server and with real clients, nothing to build:
    - [ ] In a real browser, left after 2026-11-27 (the demo can't show them, or a browser driven from outside
          can't): the map's full screen (the demo has no map); the file pickers (the system's own dialogs);
          a phone's keyboard and its Go key; the spoiler page with only its first level and an item hint
          while *next in playthrough* is hidden (the demo's seeds have every level); the logic's warning
          on screen (no demo slot whose logic doesn't fit); the slot-only hint's line in a real game
          client's chat
    - [ ] Scripts: `publish-bridge.sh`'s comparison of an existing file (a second `--publish` of one version);
          `measure.sh`; the Traefik overlay on a real Traefik; the build's refusals (a wrong hash in a lock, a
          wrong wrapper checksum)
- [ ] The registry (not this repository's): its hourly warning that deleted image manifests can't be removed for
      good: whether it still comes (`BLOB_GC_ENABLED` is in its compose file where that is kept since
      2026-11-28, as on its server since 2026-11-22)
- [ ] Standing chores since 0.23.7: the audit before a phase's release (`scripts/base-images.sh` is gone since
      0.26.13: every base image comes by a moving tag);
      `gradle/verification-metadata.xml` at each dependency change; the tooling lock at a Kotlin update; the
      Python lock at an Archipelago update; `osv-scanner.toml`'s entries run out on 2027-02-23 (orjson's on
      2027-01-31). Since 0.25.2 postgres and eclipse-temurin follow their moving labels (the user, 2026-12-15), since
      0.26.13 every other base image too; a tag is fixed again only if one ever breaks something
- [ ] The project's home is its own forge, no longer GitHub (the user on 2026-11-28: "only forge from now and
      yes everything needs to be migrated to forge especially releases"). Branches, pull requests and tags go
      there since 0.23.11. Still to do:
    - [x] the 163 releases made on GitHub (v0.1.1 to v0.23.10, pre-releases without files) copied to the forge
          on 2026-11-28, each dated by its tag; counted there (163), their texts not compared one by one
    - [ ] `scripts/publish-bridge.sh` makes the release on the forge too, besides the one on GitHub with `gh`
          (the user on 2026-11-28: pre-releases on both). The forge's address and token are the machine's
          settings, as `IMAGES` is: not in the repository. The GitHub one needs the tag there, which the
          mirror brings: the script has to wait for it or say that it isn't there yet. Until then the forge's
          release is made by hand. With it `deploy.sh`'s wording, `DEVELOPMENT.md` and `OPERATIONS.md`
    - The repository on GitHub stays, not archived: the forge pushes to it as a mirror (set up by the user,
      said on 2026-11-28). Nothing is pushed there by hand
- [ ] **Tabs in the Management Panel** (the user, 2026-12-16: "Tabs in Management Panel for Session Management and
  General -> General should also get a rework to tidy up the space"): the panel split into two tabs, *Session
  Management* and *General*; *General* reworked so its space is tidier
- [ ] **A session dropdown on the dashboard** (the user, 2026-12-17: "Admins/Users should have a dropdown on
  dashboard if there is more than one session THEY can at least see"): an Administrator or a user who may see more
  than one session (watching counts) picks the dashboard's session from a dropdown; with only one, nothing changes
- [ ] **A date line in the live feed** (the user, 2026-12-19: "Live feed seperator line for date"): where the date
  changes between two events, the feed shows a separator line with the new day's date
- [ ] **A page of the games' links and a wiki per APWorld** (the user, 2026-12-20: "After the Admin-Panel rework: A
  page to save links to games like APWorld (if present) to Pagelink. This should also include a small wiki per
  APWorld for generating games + and general instructions for this apworld version (starting with only one version,
  because this needs rework on the server, see point after this)"): after the Management Panel's rework (*Tabs in
  the Management Panel* above), a page that keeps each game's links (its APWorld, if there is one, and its page),
  and a small wiki per APWorld: how to generate with it (its YAML's options) and general instructions for that
  APWorld's version. At first one version per APWorld; several only with the multi-version support below
- [ ] **Several versions at once** (the user, 2026-12-20: "MultiVersion Support: Archipelago it-self; APWorlds (one
  version per session otherwise they clash)"):
  - Archipelago itself: more than one release installed and chosen per session (the gateway already lists its
    releases and runs a session on the one it was generated with: to look at what's missing, after Phase 26's
    gateway)
  - APWorlds: several versions of an APWorld kept, one version per session (two versions in one session clash)
- [ ] **Last activity as time ago** (the user, 2026-12-20: "slot: last check <time ago> + last connection <time ago>;
  player: last connection <time ago>"): a slot shows when its last check was made and when it was last connected,
  each as a time ago (e.g. "5 min ago"); a player shows when they last connected, as a time ago
- [ ] **"Complete" only with the goal** (the user, 2026-12-20: "games are showing completed even tho they did not
  send their finish yet. just all checks are done"; "add that as TODO for PH27"): a slot with every check done but
  no goal sent shows as complete. Looked at that day: the tracker's `statusOf` (`SessionState.kt`) puts `COMPLETE`
  (every location checked, `Player.complete`) before `GOAL`, and `PlayerStatus.done` counts it as done, so the
  dashboard's goals count (`goals`, `Overview.kt`) and "finishable" (`Sessions.kt`) take it as finished; the
  session's own end (`isDone`) already waits for the goal or a release. To decide: what such a slot shows instead
  (still online or idle with "all checks done", or a status of its own) and whether it counts as done anywhere
- [ ] **Minecraft Dig shown as released without a release** (the user, 2026-12-20: "also minecraft dig shows released
  even tho it was not released"). Looked at that day: a slot is `RELEASED` when the tracker saw a `Release` print for
  it (`SessionState.kt`, the `"Release"` case, or a release in the kept feed) unless it came within 5 s after its
  goal (the automatic release, `AUTO_RELEASE_MS`); so either MultiServer printed a release for that slot (its
  client, the hosted server or something of ours asking for one), or its goal wasn't seen and the automatic release
  at the goal counted as a release of its own. To find: the session's feed and the game server's log around that
  release (who released, whether a goal came)

## Phase 28: Adjustments for New Sessions (planned)

*The user, 2026-12-17: "TODO: Phase 27 - adjustments for new sessions"; Phase 28 since 2026-12-18 (the user: "Phase
27 -> 28"). Done points move to [DONE.md](DONE.md).*

- [ ] **A player's own hints** (the user, 2026-12-17: "Additional Hint system: Player can hint by themselves up
  to 2 items they need --> only the slot never the location (this can do only supporter and up)"): a player asks
  for a hint for up to 2 items they need by themselves; such a hint says only the slot the item is in, never its
  location. A hint with the location stays with Support and up
