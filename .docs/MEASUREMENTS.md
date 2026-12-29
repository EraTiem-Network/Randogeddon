# Measurements

`scripts/measure.sh` measures a local stack in WSL (`./scripts/demo.sh` running, both demo sessions playing). The
numbers below are the latest (0.18.4, 2026-11-18, 32 threads); Phase 18's steps, what they changed and its code audit
are in Git's history (`.docs/MEASUREMENTS.md` before Phase 22) and the CHANGELOG.

## Build

| What | Time |
|---|---|
| from nothing (BuildKit's cache cleared) | 446–647 s |
| after a change to the tracker's code / the web app's | 149 s / 193 s |
| after a comment only | 63 s |
| nothing changed | 3 s |

The image build then kept Gradle's task results, the native images and Binaryen's optimisation (the old app's wasm) in
its cache mount; without Gradle since 0.26.31.

## The old app's page files (0.18.4)

The old web app's (Compose on Kotlin/Wasm, the dashboard until 0.25.10, deleted since 0.26.1), kept as history.
Compressed once in the image's build (`.br` and `.gz` beside each); the tracker sends them as they are (about 10 ms of
its time per page load).

| File | Plain | gzip | Brotli |
|---|---|---|---|
| `webApp.js` | 715 KB | 103 KB | 80 KB |
| Compose's Skia wasm | 7,241 KB | 2,967 KB | 2,348 KB |
| the app's wasm | 4,236 KB | 1,328 KB | 986 KB |
| **all** (with `index.html`, `page.js`, `theme.js`) | **12,221 KB** | **4,408 KB** | **3,422 KB** |

Browsers take Brotli over HTTPS. The fonts loaded only when chosen. The first screen (headless Chromium, local, until
the session's state showed): 1.2–1.7 s, mostly the wasm compiling; on a real connection the 3.4 MB decided it.

## Images

| Image | Size | Inside |
|---|---|---|
| tracker | 347 MB | the native tracker ~100 MB, the bridge's builds 46 MB, the web app 26 MB |
| gateway | 725 MB | the native gateway ~90 MB, Archipelago and its Python packages, `libtk8.6` |

The `minecraft` image (0.21.6) isn't measured yet: Java 17, Forge and the mod.

## Containers and the API

| Container | Idle (2 sessions playing) | With 60 viewers (15 logged in, 45 by share link) |
|---|---|---|
| tracker | 0.5 %, 103–173 MiB | 0.8 %, 130 MiB |
| gateway | 0.5 %, 459 MiB | the same |
| PostgreSQL | 0.0 %, 90 MiB | ~3 %, 91 MiB |

- Each session is looked at by one poller (every 750 ms while anyone follows it); its streams wait for that.
- Answers (median of 20): `GET /api/me`, `…/state`, a share link's state, a stream's first event 1.5–3.7 ms; the
  panel's overview 2.9 ms.
- One login holds at most 20 streams (`OpenStreams.MAX`); a share link allows 60 requests a minute per address.

**Looked into and left as they are:** the gateway's memory is mostly its running MultiServers (~330 MB each, the native
gateway ~90 MB); the tracker's heap grows before the native image's collector collects (up to a share of its 2 GB),
nothing kept; the bridge's builds in the tracker image (downloads; packing them would save 20 MB).

## The switch (0.26.11): the Kotlin gateway and the Elixir one

The user, 2026-12-20: "compare the 2 builds locally one by one and present/save results". Measured on 2026-12-21 in
WSL, one after the other, never both at once: the Kotlin gateway of `v0.26.10` (its Kotlin unchanged since 0.26.1),
then the Elixir gateway of 0.26.11 (`v0.26.10` with this version's files). Each from a clean clone, `./scripts/demo.sh`
(both demo sessions with their simulated players), 60 s, then `./scripts/measure.sh --build`. Only the gateway
differs; the tracker, the web app and Minecraft are the same code.

| What | Kotlin (0.26.10) | Elixir (0.26.11) |
|---|---|---|
| build from nothing (no cache) / nothing changed | 730 s / 4 s | 556 s / 3 s |
| gateway image | 781 MB (native gateway 93 MB) | 1024 MB (the release 78 MB) |
| gateway, idle: CPU, memory | 1.07 %, 823 MiB | 0.66 %, 651 MiB |
| gateway, 20 viewers: CPU (most), memory (most) | 6.1 %, 824 MiB | 2.3 %, 652 MiB |
| tracker, idle / 20 viewers | 110 MiB / 8.9 %, 108 MiB | 104 MiB / 10.9 %, 118 MiB |
| `GET /api/me`, median | 2.7 ms | 1.6 ms |
| `GET /api/admin/sessions`, median | 6.1 ms | 2.9 ms |
| a session's state (57 KB), median | 2.0-2.8 ms | 1.6 ms |
| a stream to its first event | 4.9-9.1 ms | 3.8-4.7 ms |
| 20 viewers for 60 s: updates (none without) | 694 (0) | 877 (0) |
| first screen: dashboard drawn, median | 331 ms | 323 ms |

- The build is shorter because the Kotlin gateway's native image is no longer built (its tests still run).
- The gateway's memory is mostly its two running game servers and the zygotes; the Elixir gateway with its two
  zygotes per release holds 170 MiB less.
- The API's answers come from the tracker, which asks the gateway little; the differences there are mostly the
  machine's load at the time, not the gateway.
- The image is 243 MB larger: its base is Debian 13 (`python:3.12-slim`) instead of Debian 12, with the runtime's
  libraries. Looked into in 0.26.12: Debian 13's SDL2 brought Mesa's drivers through `libgbm1` (LLVM, z3), and
  without them (`libgbm1` built again without its backend) the gateway image is 802 MB, 21 MB above 0.26.10's.
- The first Elixir try showed a bug: without the `temp_parent` option the APWorlds' list failed, and with it every
  generation (502); fixed in 0.26.11 before these numbers.

## The tracker's switch (0.26.25): the Kotlin tracker and the Elixir one on live's data

Measured on 2026-12-26 in WSL on a copy of live's database and data folder (2 sessions with 28 and 1 slots, about
48,000 events), the same gateway for both, one tracker after the other.

| What | Kotlin (0.26.24) | Elixir (0.26.25) |
|---|---|---|
| tracker image | 348 MB | 324 MB |
| start to its first answer | 0.4-0.6 s | 0.9 s |
| memory after 716 different questions, game servers asleep | 264 MiB | 318 MiB |
| memory with both game servers and 8 PopTrackers running | 130-148 MiB | 345-376 MiB |
| CPU then | 0.3 % | 2-9 % |
| `GET /api/me`, median | 1.2 ms | 1.3 ms |
| `GET /api/sessions`, median | 1.2 ms | 2.1 ms |
| a session's state, median | 1.4 ms | 1.7 ms |
| a slot's details, median | 6.9 ms | 6.1 ms |
| 100 events of the feed, median | 1.8 ms | 2.0 ms |
| `GET /api/admin/users`, median | 2.9 ms | 4.3 ms |
| `GET /api/admin/trackerpacks`, median | 518 ms | 468 ms |

- The first try on this data needed 950 MB to 1.27 GiB and up to 25 % CPU at rest, `/api/me` 33 ms: every login's check
  and every watcher copied whole sessions with their kept dashboard out of the sessions' table. The demo's small
  sessions hadn't shown it.
- The Elixir tracker takes more memory than the native one: Erlang's own code and system take about 140 MB of it. Its
  limit is 2 GB.
