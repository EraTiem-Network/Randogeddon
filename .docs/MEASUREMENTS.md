# Measurements

`scripts/measure.sh` measures a local stack in WSL while `./scripts/demo.sh` runs (both demo sessions playing). Older
numbers are in Git's history (`v0.26.31`, and before Phase 22).

## Kotlin (0.26.1) and Elixir with TypeScript (0.26.31)

2026-12-19 and 2026-12-29, the same computer (32 threads), 60 s after the demo's start, 20 viewers for 60 s. Two numbers
are two runs.

| What | 0.26.1 | 0.26.31 |
|---|---|---|
| the three images built from nothing | 563 s | 361 s, 364 s |
| tracker / gateway / minecraft image | 327 / 781 / 639 MB | 307 / 766 / 639 MB |
| the page's files: plain / gzip / Brotli | 1,522 / 413 / 323 KB | 527 / 170 / 146 KB |
| first screen drawn, median | 575 ms | 220 ms, 207 ms |
| tracker, memory: idle | 131 MiB, 151 MiB | 271 MiB, 270 MiB |
| tracker, memory: 20 viewers (most) | 152 MiB | 305 MiB, 307 MiB |
| tracker, CPU: idle (one sample) | 0.8 % | 2.3 %, 7.5 % |
| tracker, CPU: 20 viewers (most) | 3.5 % | 9.5 %, 16.3 % |
| gateway, memory: idle | 834 MiB, 843 MiB | 653 MiB, 635 MiB |
| gateway, CPU: 20 viewers (most) | 0.9 % | 2.9 %, 3.7 % |
| `GET /api/me`, median | 2.5 ms | 1.9 ms, 2.1 ms |
| `GET /api/admin/sessions`, median | 4.8 ms | 4.1 ms, 4.5 ms |
| a session's state (54-56 KB), median | 1.7 ms, 1.9 ms | 1.9 ms, 1.9 ms |
| a stream to its first event | 3.3-3.7 ms | 2.2-2.8 ms |

- Builds after a change (all images, with checks and tests): the tracker's code 122 s, the gateway's 121 s, the web
  app's 35 s, nothing 9 s.
- Better: build, page, first screen, the gateway's memory. As good: images, API. Worse: the tracker's memory (mostly
  Erlang's own) and CPU.
- The first screens aren't quite alike: the shared session's state was 55 KB then, 11 and 31 KB now (its newest events,
  at most 200).
- 0.26.31's builds ran in a builder of their own (`docker buildx create`): `measure.sh --build` clears every project's
  cache.
- The tracker starts in 0.8 s and stops in 0.8 s, but with live streams open it doesn't stop before they end (TODO.md).

## The trackers on live's data (2026-12-26)

A copy of live's database (sessions of 28 and 1 slots, about 48,000 events), the same gateway.

| What | Kotlin (0.26.24) | Elixir (0.26.25) |
|---|---|---|
| memory, both game servers and 8 PopTrackers running | 130-148 MiB | 345-376 MiB |
| CPU then | 0.3 % | 2-9 % |
| a session's state / a slot's details, median | 1.4 / 6.9 ms | 1.7 / 6.1 ms |
| 100 events of the feed / the tracker packs, median | 1.8 / 518 ms | 2.0 / 468 ms |

The demo's sessions are too small to show copying of whole sessions between processes (the first try took 1.27 GiB
here): measure changes to the sessions' processes on such data.
