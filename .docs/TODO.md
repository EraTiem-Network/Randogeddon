# Randogeddon To-Do List

What is open and planned, phase by phase, roughly in order. Finished points move to [DONE.md](DONE.md). `Open:` marks
decisions that are not made yet.

## Conventions

- **Addresses:** the app runs at `BASE_DOMAIN`, each session's game server at `<session-id>.<BASE_DOMAIN>:443`.
    - TLS only (`wss://`). Old or unmaintained mods may only speak `ws://`: test every game of a session with its real
      client before session day; for those, Randogeddon Bridge gives a `ws://localhost` address.
- **Backups:** the whole VM/container through Proxmox Backup Server (database, saves, seeds, state).
- **Generated passwords** (logins, rooms, slots, ...): at least 32 characters, with lower- and upper-case letters,
  digits and symbols, from a cryptographically secure random source.
    - Passwords typed into game clients: only printable ASCII without spaces, quotes or backslashes (some games have
      no copy and paste, and config files must not break).

## Phase 26: Rewrite the Server (finishing)

The server is in Elixir, the web app's shared code in TypeScript, Kotlin is gone (0.26.31).

- [ ] Comments that name the Kotlin source of a part ("as `SessionAdmin.kt` does", "shared's …"; about 1,200 lines in
  `elixir/` and `web/`): say what holds now or drop them, best with the next change to each file
- [ ] The tracker's stop waits for the live streams (0.8 s without viewers; with 6 connected not within 60 s, just after
  they left 41 s): on live every switch runs into the 30 s of `stop_grace_period` and ends with a kill. The dashboards
  are kept in the first second, nothing is lost. End the streams at the stop
- [ ] The tracker packs' ⓘ text (`texts/tracker-packs.ts`) says a pack's own logic is never used: wrong since 0.24.8
- [ ] `randogeddon admins --login` is described (`.env.example`, `cli.ex`) as the Administrators' way in when Authentik
  is away, but such a login doesn't act as an Administrator (`login_service.ex`)
    - Open: correct the texts, or let the link do it
- [ ] Merge Phase 26 into `main`, on the owner's word

## Phase 27: What Phase 24 Left (planned)

### Operation and releases

- [ ] Releases through Jenkins, not Forgejo Actions: to plan
- [ ] `scripts/publish-bridge.sh` makes the release on the forge too, besides the pre-release on GitHub (decided:
  both). The forge's address and token are the machine's settings (as `IMAGES`), never in the repository. GitHub needs
  the tag first, which the forge's push mirror brings: wait for it or say that it is missing. Until then the forge's
  release is made by hand. With it: `deploy.sh`'s wording, `DEVELOPMENT.md`, `OPERATIONS.md`
    - Decided: the forge is the project's home; GitHub stays as its mirror, nothing is pushed there by hand
- [ ] **Folders or database** (wish: everything in the database if possible): list all that is stored in folders, then
  decide with the owner for each: `data/` (the sessions' seeds, saves and `room.json`, `old/`, APWorlds, tracker
  packs, game icons, seed uploads, PopTracker's folder), `minecraft/`'s worlds, the tracker's state volume with the
  TOTP key
    - To weigh: MultiServer, Generate.py, PopTracker and Forge need files (written out for a run and taken back);
      dumps and backups grow (606 MB in `data/`, 450 MB of it packs); the key must not lie beside what it encrypts
- [ ] `osv-scanner.toml`: orjson's entries end on 2027-01-31, Pillow's on 2027-02-22, setuptools' on 2027-02-23. By
  then look for a fixed version that Archipelago takes, else set a new date with the owner
- [ ] Standing chores: the audit before a phase's release; the Python lock at an Archipelago update. Decided: base
  images by a moving tag alone, fixed again only if one breaks something
- [ ] The registry (not this repository): does its hourly warning that deleted image manifests can't be removed for
  good still come (`BLOB_GC_ENABLED` is set)?
- [ ] Scripts not tried: `publish-bridge.sh`'s comparison with an existing file (a second `--publish` of one version);
  the Traefik overlay on a real Traefik; the image build's refusal of a wrong hash in a lock

### Security and robustness

- [ ] One user per session for Archipelago's processes (decided: later): they share one, so a world's code can change
  another session's files and read another game server's memory. The directories change, existing sessions' move
- [ ] With it, what these processes reach on the network: an uploaded APWorld's code can open connections to the
  internet, the database's port and the tracker; bind the gateway's internal API to one address
- [ ] World Locks as a sealed `.apworld` in the image's `worlds/` (decided): the `Dockerfile` zips
  `apworlds/world_locks/` into `worlds/world_locks.apworld`. The seeds' bundled hash (`world_hashes.ex`) must read the
  zip's entries by the same relative paths (without the top folder), so it stays the same for existing seeds. Try
  Archipelago loading it, and a running World Locks session after the deploy
- [ ] Left by the review: a game's part of the spoiler log that the views don't read is only in its text; the content
  policy allows inline styles (drop once the web app needs none); the live sessions' refresh reads `sessions` four
  times; a notice when the nightly dump fails, beyond the deploy's line; read-only roots for the gateway and the
  minecraft service; a test that `admins --grant` and `--reset-2fa` end the account's logins

### Sessions, slots and the feed

- [ ] **"Complete" only with the goal:** a slot with every check done but no goal shows as complete: `status_of`
  (`state/output.ex`) puts `:complete` before `:goal`, and `PlayerSummary.done?` counts it as done (the goals' count,
  "finishable"). The session's own end already waits for the goal or a release
    - Open: what such a slot shows instead (online or idle with "all checks done", or a status of its own), and
      whether it counts as done anywhere
- [ ] **Minecraft Dig shown as released without a release:** a slot is released when a `Release` print came for it,
  unless within 5 s after its goal (`@auto_release_ms`). So something asked for a release, or the goal wasn't seen.
  Look at the session's feed and the game server's log around it
- [ ] Hosted Minecraft Dig: a connected Dig server doesn't seem to keep its session's game server awake (players had
  to reconnect); and it should stop after a number of minutes without players that an Administrator sets, 5 by default
  (today the game servers' time)
- [ ] The gateway logged "Minecraft server … sleeps: no player for 30 min" every three seconds for a while, not once
- [ ] The live feed serves the whole session (decided): the events route serves the last 500 (`@max_events`), a
  finished session's archive 200; read the older ones from `session_events`
- [ ] The running session's whole history, for an animation of its run at the end (asked, nothing ordered): the
  database has every event (no hints), but they are deleted with the session, which isn't marked to be kept. Before it
  ends: keep it or export its events
- [ ] **A date line in the live feed** where the date changes between two events
- [ ] **Last activity as time ago:** a slot: last check and last connection; a player: last connection (today only the
  last check of a slot that is online, idle or at its goal)
- [ ] The dashboard's players: sort by the player's name, the slot's name, the player's progress, the slot's progress,
  last activity (today player, progress, activity); a button to pin oneself to the top
- [ ] **A session dropdown on the dashboard** for an Administrator or user who may see more than one session (watching
  counts); with only one nothing changes. The top card has a session switch: check with the owner whether that is it
- [ ] Sent and received as two values each, all and progression, as the checks have them, with matching symbols; also
  in the Overview's panel of the items transported (can be one PR)
- [ ] The spoiler page's *Everything*: whether a check is checked (placements carry a mark: ask what is missing), and
  for a World Key which slot it opens
- [ ] About a second remains between a key found and its slot open (the tracker looks once a second). Look again with
  Lockageddon whether it is a problem; closing it means writing the unlock the moment the key arrives
- [ ] Open: whether a release from the panel should leave the slot offline too (it shows it online, as a cheat for
  locations did before 0.24.21)
- [ ] The share link's page doesn't learn whether the logic runs, so its available and finishable pills always show as
  current; a slot's panel doesn't take the kept available checks after a tracker restart as the dashboard does (empty
  until the logic's next answer)
- [ ] The spoiler page's header kept "connecting to the tracker…" while the page was shown (seen twice in 0.23.10's
  demo, the old web app): check in the new one

### Available checks and the Blocked check

- [ ] The available checks should be more precise
    - Open: what the owner saw that looked wrong or missing, and which of PopTracker's ideas to take for our own logic
      (glitch or sequence break, visible but not collectable, a place only partly reachable; ours has two states)
- [ ] **Available checks behind a locked door** (a slot without a tracker pack): Skyward Sword HD's apworld lists
  every grass patch of a dungeon in its first room (Skyview Temple about 650, Earth Temple 141 of 141); the key doors
  are rules of the exits, which the grass never passes. Not our fault
    - Open: report it to the apworld's author; whether we do anything about such a world
- [ ] The usual Blocked lookup works out the whole tree (six items and six places a check, eight deep; 0.3 to 8.3 s on
  live) while the session's other logic questions wait, though the panel shows the short chain first. Work out the
  short chain first, the rest only for "show every way"
- [ ] The full lookup: no way to stop one once asked; the gateway's wait at its lock has no limit; a tracker that
  reconnects to the gateway ends a running one without an answer
- [ ] The Blocked check's picture, to think about: a chain whose checks are shared a lot draws many long lines across
  boxes (a kept box lights its ways); the boxes on a kept check's way stand out too, though only the kept ones are
  released (the question names them)
    - Open: whether "not fit in frame" meant more than the map's size steps (such as never shown scaled down)
    - Open: whether very dense pictures need more than today's routing (parallel upright lines between columns)
- [ ] Defaults taken for the owner to change (0.24.8 to 0.24.10):
    - available by the pack is *reachable* alone (sequence break and inspect don't count and aren't listed apart); a
      check the pack has no place for, or hides, is judged by our logic; the goal's flag stays our logic
    - eight PopTrackers at once (`POPTRACKERS_AT_ONCE`); the map mark is a folded map
    - a locked slot's game map doesn't show the pack's logic until its key is found
- [ ] Known and left (0.24.8, 0.24.9):
    - a check of a hidden section without a level of the pack's isn't hidden; a status text is one line and may be cut
    - until our logic has counted a slot (or if its count has no list), the pack's count has only the checks the pack
      judges
    - a person's total is greyed as soon as one pack slot is on its last known count, and green with one live pack
      slot even where our logic doesn't run; in the panel our logic's list is always green
    - the note of a last known count names the sleeping game server also where the gateway just didn't answer

### Maps and tracker packs

Decided: PopTracker stays an unchanged, pinned release with its source, fetched at the image's build and run as a
program of its own (GPL: nothing linked, never in the repository); games' map images never in the repository.

- [ ] Share links show only the generated map, no pack map (to add if wanted)
- [ ] A game's real map images uploaded by an Administrator, under the generated map (maybe later)
- [ ] The generated map is still several screens wide and tall for a slot with very many regions (about 850): long
  chains of one-location regions, empty room under them. Ask again if it is still too much
- [ ] The generated map (waits for the coming map changes): a text selection can't be started inside it. Known: a map
  with few regions that lead nowhere got about 5 % larger; the hovered panel gets its outline even without
  connections; choosing our logic for a slot saves nothing (its PopTracker runs on)
- [ ] The item grid (0.24.11), to look at again: it lies under the map, whose wheel zooms, so the panel is scrolled
  beside the map or by its bar; an image path that a pack's Lua builds at run time has no picture unless written out
  somewhere; a composed colour effect isn't cut off at white between two effects as in PopTracker
- [ ] A pack over 64 MB can't be uploaded (A Link to the Past's repository zip is 79 MB)

### New features

- [ ] **Creating a session together on the website:**
    - a session is created with a name; people are invited: existing accounts, or a real invitation to Randogeddon
    - each chooses a game and makes its YAML on the website; every slot's settings are saved and editable until the
      session is generated
    - a Session-Manager may play too or only manage without a slot, and can remove and edit others' slots
    - people "lock in" their settings; once all have, and the session's other settings are set (hints, locks, today's
      conditions), Generate can be pressed
- [ ] **An animation when a game is unlocked**, at once on an open page, else at the next visit; perhaps with a sound
- [ ] **The same for completed and released slots**
- [ ] **Tabs in the Management Panel:** *Session Management* and *General*; *General* reworked so its space is tidier
- [ ] **A page of the games' links and a wiki per APWorld**, after the panel's tabs: each game's links (its APWorld if
  there is one, its page), and how to generate with it (the YAML's options) plus general instructions for that
  APWorld's version. At first one version per APWorld; several only with the next point
- [ ] **Several versions at once:**
    - Archipelago: more than one release installed and chosen per session (the gateway already lists its releases and
      runs a session on the one that generated it: look at what is missing)
    - APWorlds: several versions kept, one per session (two in one session clash)
- [ ] Avatars for slots, games and users
- [ ] For the owner: upload `logo/mark-1024.png` where wanted (the Discord server's icon)
    - Open: whether the pips' six colours match Archipelago's exactly (they are from memory); whether the loading
      screen shows the mark too

### To look at on live or in a browser when it comes up

Built and tested, not seen; most of it with the old web app, so look at the new one.

- [ ] In general: day and dark theme, a phone's width, touch, full screen for all points below; the system's own file
  pickers
- [ ] The Blocked check:
    - a lookup as Support and as Session-Manager, with the game server asleep, with a lock slot, on a large real
      session (its time)
    - a full lookup that takes minutes or reaches a limit, a second question while one runs
    - its picture: the wider room for words, a large or dense real answer, the page's real full screen
    - checks released from it: support's view, a release that fails on the way, over 500 kept checks, a real session
- [ ] Cheats:
    - several items or locations: support's view, the game server stopping, hundreds of locations of a large game
    - the switch "available"
    - a location whose name ends in a space (the Elden Ring slot's 5; does the spoiler log keep the space?)
    - a cheat for locations leaves the slot offline
- [ ] The slot panel: its counts with a filter; Ctrl+C after marking text, also in the dialogs
- [ ] The windowed lists: loading while scrolling far, the bar, new events on top keeping the place, the keys, the
  spoiler's and the logs' lists, the logs' search
- [ ] The generated map: a slot with several branches (are the thin lines too pale? `treeLine` 1.6 in
  `shared/maps/layout.ts`), one of several hundred regions; the lock panel of several items, a merged box's clusters
  on hover; the space it takes in a real large slot; a click into empty space in all three views
- [ ] The three views: the switch as someone who may not change it and through the tracker's restart; over the window;
  a Mac's Command; a locked slot's Pack logic view
- [ ] The pack's map: fitted in the panel, over the window and in full screen; the corner bar, auto-fit remembered
  after a reload; the wheel's step (touchpad), drag, pinch, double tap; the tabs and the dropdown at 400 px and with
  some hundred maps
- [ ] Real packs: the Lua's file names, ID table and names read right, a variant that differs only by Lua conditions,
  an image of many megapixels (does decoding stall the page?), a WebP or GIF map; the upload through the file picker,
  the replace question, the game's and the variant's choice; a finished session's pack map; the image's 304 on a
  repeat
- [ ] While a slot with a pack is played: the pack's colours, the switch, Follow, the levels and counts and the map
  mark, the gateway's log and memory; a locked slot's key found and no PopTracker for the slots still locked; more
  pack slots than the limit; several sessions awake; the warning's pill; memory left with more slots played at once
- [ ] PopTracker: no console question with the real one; the reports of the slot whose PopTracker hung, its "Ping
  timeout"
- [ ] The item grid: a real pack on a slot of its own game, a pack whose Lua makes its grid's items, below a large
  map, the pack list's item counts, a locked slot
- [ ] Game icons: a real upload through the file picker with its shrinking, then the chip, the feed's line, a locked
  slot's icon, replace and remove (the owner's: players see an upload); the panel showing why something was refused;
  the gateway's report of a folder it can't write
- [ ] The finishable pill, and the logic's answer against a real seed; the logic's warning (a slot whose logic doesn't
  fit)
- [ ] Lockageddon: the handed-out item after a restart of the tracker and of the game server (once, not again);
  whether the game server's own item-sent packet reaches the tracker; the map's lines
- [ ] Real clients: a player's text client (our own connections not announced); the slot-only hint's line in a game's
  chat
- [ ] Discord: how the changelog's two messages look (the owner's); an archived post
- [ ] The bridge's page from a running bridge, the `windows-arm64.exe`'s icon
- [ ] Others: a phone's keyboard and its Go key; the spoiler page with only its first level and an item hint while
  *next in playthrough* is hidden; the unreadable save's wording in English; a server that gives up after five crashes

## Phase 28: Adjustments for New Sessions (planned)

- [ ] **A player's own hints:** a player can ask by themselves for a hint for up to 2 items they need; it says only
  the slot the item is in, never the location. A hint with the location stays with Support and up
