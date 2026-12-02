# Randogeddon To-Do List

What's open and planned, phase by phase; items within a phase roughly in implementation order. The finished
phases (1 to 23) are in [DONE.md](DONE.md).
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

## Phase 24: what was noted for later (planned)

*The user on 2026-11-23: the new locks' APWorld "done in Phase 24 as all the currently Later will be as well".*

- [ ] Lockageddon, still to try (its steps and what was tried on 2026-12-01 are in DONE.md): the handed-out item
      after a tracker restart and after a game server restart (once, not again); whether the game server's own
      item-sent packet reaches the tracker; the map's lines in a browser (the demo has no map, so on live)
- [ ] The map of 0.24.3, not seen yet (the rest was looked at on live on 2026-12-01, in DONE.md): a lock panel
      of several items ("One of these opens what lies behind"); whether a merged box's clusters still read on
      hover (nothing marks where one former group ends); a tap on a touch screen; light; phone width
- [ ] The map still spread out where a slot has very many regions (seen on live on 2026-12-01 with 0.24.3, a slot
      of about 850 regions): its branches stand closer than before, but the map is still several screens wide
      and tall, with long chains of one-location regions a full column each and empty room under them. The
      boxes' and gaps' own measures were not what the user chose that day; to ask again if it is still too much
- [ ] The finishable pill of 0.24.4, not seen yet (built and tested without a browser, in DONE.md): the hollow
      flag before a slot's state on the real canvas, light and dark, its tip, the count on a person's card, the
      greyed one while the logic doesn't run; and the logic's answer against a real seed (the tests use
      stand-ins for Archipelago's worlds)
- [ ] Found while building 0.24.4, left alone: the share link's page never learns whether the logic runs, so its
      available pill (and now the finishable one) always shows as current; a slot's panel doesn't take the kept
      available checks after a tracker restart as the dashboard does (empty until the logic's next answer)
- [ ] How the available checks are worked out, looked at again: they should be more precise than they are now
      (asked for on 2026-11-23)
- [ ] Sent and received as two values each, all and progression, as the checks have them, with matching symbols;
      in the Overview's panel of the items transported too (asked for on 2026-11-23; can be one pull request)
- [ ] The spoiler page's *Everything*: whether a check is checked (asked for on 2026-11-23; the placements carry a
      mark since 0.23.2.8: to look at with the user what is missing), and for a World Key which slot it opens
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
- [ ] Standing chores since 0.23.7: `scripts/base-images.sh` and the audit before a phase's release;
      `gradle/verification-metadata.xml` at each dependency change; the tooling lock at a Kotlin update; the
      Python lock at an Archipelago update; `osv-scanner.toml`'s entries run out on 2027-02-23;
      its entry `PYSEC-2026-3447` is reported as unused since 2026-11-27
- [ ] Left from 0.23.11 (2026-11-27): about a second remains between a key found and its slot open (the
      tracker looks once a second; one of six unlocks in the demo was refused once). Closing it means
      writing the unlock the moment the key arrives (the tracker's session state), not at the next look
- [ ] Found on 2026-11-27, not looked into: the spoiler page's header kept "connecting to the tracker…"
      while the page itself was shown (seen twice in the demo of 0.23.10)
- [ ] Not tried from 0.23.11: the save's new wording in English; a server that gives up after five
      crashes (its count, 4)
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
- [ ] The bridge's page: a copy option for the slot's name (asked for on 2026-11-23)
- [ ] The bridge's page: a copy option for the address as `127.0.0.1:{port}` besides `localhost:{port}` (asked for
      on 2026-11-29). Found on live that day: a player's Minecraft on Windows got "connection refused" with
      `localhost:{port}` and connected with `127.0.0.1:{port}`. The bridge listens on `127.0.0.1` only, so a PC
      that takes `localhost` as the IPv6 address finds nothing there; the bridge itself reached the server
      (its calls answered, no tunnel request ever arrived)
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
- [ ] Maps: the games' real map images, uploaded by an Administrator, under the generated map (from Phase 22; the
      user: maybe later). Never in the repository: they are the games' own images
