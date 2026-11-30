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

- [ ] **Lockageddon**, the locks' new APWorld (the name chosen by the user; World Locks stays as it is for the
      sessions made with it, a new session uses Lockageddon):
    - the keys take no other game's fillers: the Lockageddon slot has locations of its own that hold ordinary
      items of the pool, handed out by the game server when a key is found (its console's `/send_location`, sent
      by the gateway: no client that has to run; to try first against a slot nobody is connected to). What is
      handed out that way is no cheat: a line of its own kind in the feed
    - a key is `Key to {slot}`; a known game may have its own word (`Boat to {slot}` for The Wind Waker), which
      then needs its plural too: one key for worlds that open together is `Keys to {A} and {B}` (or, with the
      games' own words, `{X}, {Y} and {Z} for {slot names}`: each game's word, then the slots)
    - a YAML that could roll its game is refused, and a second slot of it (as for World Locks since 0.23.6)
    - the form's rework, the SyncLocks and several keys a world: the next point
    - The plan (2026-11-29): [LOCKAGEDDON.md](LOCKAGEDDON.md), its scope, how it fits the code, seven steps in
      order with their tests. Decided with it: each step is one pull request into the phase branch; the first
      is `/send_location` tried against a slot nobody is connected to (Archipelago 0.6.8's MultiServer read and a
      probe), and if that doesn't work without a client the plan goes back to the user; Lockageddon is a world of
      its own beside World Locks (`apworlds/lockageddon/`, which the image brings as it copies all of
      `apworlds/`), World Locks and its hash stay for the seeds made with it; the names in Archipelago's tables
      are numbered (they can't depend on the seed), `Key to {slot}` is what the tracker shows
    - Step 1 done (2026-11-29): **`/send_location` works for a slot nobody is connected to**: the item is queued for
      its receiver (who gets it when connecting), the check is registered and saved, a second command for the same
      location does nothing, also after a restart. Found in 0.6.8's `MultiServer.py` and proved by
      `archipelago/tests/send_location_probe.py` (run by `test_send_location.py` where `AP_HOME` names a release: the
      gateway image's Python tests; skipped in the sandbox, run by hand there with 20 checks ok). Step 5 has to send
      the location by number (names are fuzzy-matched), can't read success from the console (a number the slot lacks
      is dropped silently) and so reads the checked locations from the room, and makes its own feed line (the game
      server's goes to connected clients only): [LOCKAGEDDON.md](LOCKAGEDDON.md), *Step 1: the finding*. The plan
      goes on with step 2. The open questions below: none answered by then
    - Step 2 done (2026-11-30): the APWorld `apworlds/lockageddon/` with its tests (see DONE.md). Answered by the
      user on 2026-11-30: one location per key, so the pool stays even; with several keys a world **any one of them
      opens it**; the slot is named **`Lockageddon`** (not `Locks`: step 3/4 must refuse a YAML that could roll
      Lockageddon under that name, and World Locks' `Locks` refusal stays for it); early keys kept; the number of
      keys picked per world within its range. The slot data's `locks` is `{key: {slots, location, location_id}}`
    - Open: the game clients' chat names the keys as Archipelago's tables do (`Lockageddon Key 3`), only
      Randogeddon's pages say `Key to Alice`: accepted? Recommended: yes, no way around it was found
    - Open: the key names in German too (`Schlüssel zu {slot}`, the games' words) or English everywhere.
      Recommended: both languages, as every text
    - Open: which games have their own word besides The Wind Waker's *Boat* (with its plural). Recommended: a
      table in `shared` that starts with that one; each further word is the user's to give
    - Open: with several keys a world, the key's name: `Key 2 to {slot}` or `Key to {slot} (2 of 3)`.
      Recommended: the second (any one key opens the world, so *2 of 3* is only a count: the wording may need a
      second look)
    - Open: the feed's new line: its words, and whose line (the Lockageddon slot's, as in Archipelago, or the
      finder's). Recommended: *{item} for {player}, handed out for the key to {slot}*, the Lockageddon slot's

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
- [ ] The locks in the new session's form, reworked for Lockageddon (asked for on 2026-11-23): the locks' drop-down goes, only the
      mixed mode stays:
    - a checkbox that turns locking on
    - the mixed mode as it is (each world set locked, unlocked or random)
    - a bar for the random ones: how many of them start unlocked at least. Its least: 1, or 0 if at least one world
      is set unlocked; its most: the number of random worlds minus 1 (all of them open would make random pointless)
    - an option to have that number itself picked by chance within the bar's range
    - settings for the locks' progression balancing and accessibility (shown when locks are used)
    - (added on 2026-11-23, after a look at SlotLock, which is not used:) the keys without removing other games'
      fillers: the Locks slot with locations of its own that hold ordinary pool items, handed out by the game
      server itself (its console's `/send_location`, which the gateway can send: no client that has to run); until
      then the form says how many fillers the keys take, and a generation without enough of them is refused with
      that reason
    - worlds that open together, a SyncLock: a drop-down *SyncLock 1*, *SyncLock 2*, … per slot, which grows by
      itself. Once *SyncLock 1* is set on two slots, *SyncLock 2* is offered, to the other slots only (not to the
      two that make up *SyncLock 1*). With a third slot in it, all of its slots are offered every other SyncLock
      there is (one of them switching still leaves two). A SyncLock with a single slot can't be generated: taking
      one of a SyncLock's last two slots out of it blocks *Generate* until it has two again or none. A SyncLock
      that loses all its slots is gone, and every higher one moves down a number (*SyncLock 2* becomes
      *SyncLock 1*): no gaps in the numbers (the user, 2026-11-23)
    - several keys a world: a fixed number or a range picked by chance, for all worlds or per slot
    - Open (2026-11-29, with the plan): the range picked by chance once for all worlds or for each world.
      Recommended: for each world, within the range set for it. The rework is step 6 of
      [LOCKAGEDDON.md](LOCKAGEDDON.md)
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
