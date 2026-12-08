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

- [ ] Windowed lists (board task "All paged lists become windowed lazy lists", in DONE.md), built and tested
  without a browser: **unchecked in a browser** (no PostgreSQL here for page-look, and the canvas can't be clicked):
  the feed (docked, floating, share link), a person's and a slot's dialog (checks, items, connections, activity),
  the pack map's places and checks, the playthrough, the spoiler's placements, paths and full log, every log tab.
  To see: rows load while scrolling and the bar doesn't jump; new events on top keep the place unless on top; a
  short list stops loading; Page up/down, Home, End once a list has the focus; day and dark, a phone's width; the
  log's and the full log's search jumps to the line found. Lists inside a dialog are now boxes of their own (at most
  420 dp, the spoiler's 600 dp) with their own scroll bar inside the dialog's
- [ ] **0.24.18, the Blocked check resolved fully** (in DONE.md), not seen: a full lookup that takes minutes or
  reaches a limit (300 s, 20000 checks, 1000 boxes, 2000 lines; the demo's chains are 4 deep and take a second,
  the depth beyond 8 is covered by the script's tests alone); the line for a second question while one runs; a
  real session. To think about: a chain whose checks are shared a lot (seen in the demo: a score check waiting
  for 18 items) draws many long lines across boxes in between; a kept box lights its ways, which is how to read
  it. Not built: a way to stop a full lookup once asked; the gateway's wait at its lock has no limit; a tracker
  that reconnects to the gateway ends a running full lookup without an answer
- [ ] **0.24.18, a cheat for several items or locations** (in DONE.md), not seen: support's view; a phone's
  width; a location checked to the slot through the list; the game server stopping on the way; more than 500 kept
  checks released from the Blocked check's picture (they go in parts of 500, a log entry each); a real session
- [ ] **0.24.19** (in DONE.md: the Blocked check picture's routed lines, Randogeddon's mark, the cheats' switch
  "available", the spoiler log's lists fixed, Discord told at the live switch), not seen: the switch "available"
  in a browser (pressed, the tip where it can't be pressed, "nothing reachable"; its data was checked over the
  API); the picture after the words' room was
  widened; the bridge's page served by a running bridge and the `windows-arm64.exe`'s icon; a phone and each
  theme; how the two messages look in Discord (the user's to look at); live with a real session's dense answer
- [ ] **0.24.20** (in DONE.md: a cheat for many locations no longer holds the game server, marking text no longer
  scrolls the page), not seen: a slot with hundreds of locations of a game with thousands (the demo's largest had
  135) and live; Ctrl+C after marking; a phone's touch; the dialogs. Noticed while testing, not changed: a selection
  in one part of a page stays marked while another is made in a different part (each part has its own selection)
- [ ] **0.24.21, a cheat for a location whose name ends in a space** (in DONE.md), not seen: in the demo (its
  games have no such name) and on live with the Elden Ring slot's 5 locations; whether the spoiler log's placements
  keep a name's end space (a location checked to a slot from another world, an item hint)
- [ ] **0.24.21, a cheat for locations no longer makes the slot look online** (in DONE.md), not seen: in the demo
  and on live. To decide: whether a release from the panel should leave the slot offline too (it still shows it
  online the same way)
- [ ] **0.24.19, to decide or do by the user**: upload `logo/mark-1024.png` where wanted (the Discord server's
  icon); whether the pips' six colours should be matched exactly to Archipelago's own (they are from memory);
  whether the loading screen should show the mark too; whether very dense pictures need more than this routing
  (the rooms between columns still fill with parallel upright lines where many different checks are targets)
- [ ] **0.24.18, the changelog into Discord** (in DONE.md; on live and both summaries posted on 2026-12-07), not
  seen: how the two messages look in Discord (the user's to look at); a post that was archived meanwhile. Every version's PR from now on writes its section in
  `discord/CHANGELOG.en.md` and `discord/CHANGELOG.de.md`
- [ ] **0.24.17, release checks from the Blocked check's picture** (on live since 2026-12-07 10:34 UTC), not seen: support's view
  (their path and wording), a release that fails on the way, the page's real full screen, a real session. To
  think about: the boxes on a kept check's way stand out too, though only the kept ones (the accent edge) are
  released; the question names them
- [ ] **Available checks behind a locked door** (the user, 2026-12-06: "we have a problem with available checks:
  If I search for the skyview temple small key from SSHD slot in blocked checks it shows that the bomb bag is
  needed. But why is every grass patch behind the door shown as available/reachable?"). Found (read on the
  running server, 2026-12-06): the slot has no tracker pack, so the count is the session's logic, which asks the
  game's apworld; that apworld lists every grass patch of a dungeon in the dungeon's first room (Skyview Temple:
  about 650 patches, none in the rooms behind its key doors; Earth Temple: 141 of 141), each with the rule "sword
  or beetle or bombs or bow or whip". The key doors are rules of the rooms' exits, which the grass never passes.
  Nothing of ours is wrong; the apworld's generator believes the same. Open, the user's to decide: report it to
  the apworld's author; whether we should do anything about such a world on our side
- [ ] **0.24.16, the Blocked check's picture with the map's sizes** (on live since 2026-12-07 10:34 UTC; in DONE.md), not seen: the page's real
  full screen (the browser gives it to no automated click; the step itself and the way back were seen), a large
  real answer over the window, a phone's width. Read as: the picture gets the map's size steps; if the user meant
  more by "not fit in frame" (such as never shown scaled down), that is still open
- [ ] 0.24.15 on live (in DONE.md), not seen: a run ended for a console question with the real PopTracker (no
  question comes up any more; tested with a stand-in process); the reports of the slot whose PopTracker hung as
  the website shows them (its process runs on without a failure, which it couldn't without reporting)
- [ ] 0.24.14 on live, not seen: a player's real text client (the game server's log has our own connections as
  "not sent")
- [ ] **0.24.14, the Blocked check for a check or an item as a picture** (built, in DONE.md): not seen yet at a
  phone's width, in Support's view, and with a large real session (how big every way gets, how long an item with
  many copies takes)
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
- [ ] 0.24.13 on live (since 2026-12-06 12:25 UTC, in DONE.md), to watch and to think about:
  - a lookup works out the whole tree (every way, six items and six places a check, eight deep) although the
    panel shows the short chain first: 0.3 to 8.3 seconds on the live session, 7.7 seconds once in the demo, and
    the session's other logic questions wait that long. Working out the short chain first and the rest only for
    "show every way" would make the usual lookup quick
  - one slot's PopTracker (the same pack each time) and its "Ping timeout": not only after a start, as noted
    first; it never stopped (see 0.24.14 below)
- [ ] 0.24.13, not seen or tried yet: a lookup as Support and as a Session-Manager in a browser (the route's
      roles are tested; seen as the Administrator), with the game server asleep (the button off and its note; the
      409 is tested), on a session with a lock slot (a key in the chain; tested), on a large real session (how
      long it takes: 0.0 to 0.8 seconds in the demo of six slots; the limit is 20 seconds, and the session's other
      logic questions wait that long); the chain at a phone's width; the risen map of a real large slot in a
      browser (its layout was run on that slot's real structure and looked at as a picture; in the demo a slot of
      some 40 regions was seen)
- [ ] 0.24.13, known and left: a lookup holds the session's usual logic questions while it runs; the item's
      colour in the chain is plain where the tracker has no classification for it at hand; a slot renamed with an
      alias gets its open checks from the slot's details (the cheats' names route goes by the real name); a map
      taller than 900 dp by the old rule changes its look as it grows past that (below it nothing changes)
- [ ] The user asked on 2026-12-06 (a side question) whether the running session's whole history is kept, to
      animate a run-through at its end. Found on live (read only): the database has every event since its first
      start (some 35,000, each with its time; no hints), nothing is pruned while the session exists, but the
      events are deleted with the session and a finished session's archive keeps the last 200 only, the session
      isn't marked to be kept, and the tracker has no way yet to read the whole history from the database (the
      open point on the events route below). Nothing was asked to be built; before that session ends: keep it,
      or export its events
- [ ] 0.24.12 on live (since 2026-12-06 10:25 UTC, in DONE.md), watched for half an hour after the switch: the
      eight PopTrackers stayed at 2.7 GB together and the gateway at 3.3 of 5 GiB (0.24.9's first wake was 1.7 GB
      with six); one slot's PopTracker lost its connection three times in the first three minutes ("Ping
      timeout", started again by itself each time) and none after. To look at again when more slots are played
      at once: the memory's headroom (1.7 GiB) with the limit of eight
- [ ] 0.24.12, not seen or tried yet: the switch as someone who may not change it (another player, support, a
      watcher, a share link: the route's refusals and the detail's flag are tested, the panel without the switch
      wasn't looked at); the choice through the tracker's restart in the demo (tested, not seen); the day theme in
      a browser (the preview pictures have it); touch (a tap pins, no hover); Command on a Mac; a locked slot's
      Pack logic view and one whose pack never reported (checked and open only; tested, not seen); a pack's
      PopTracker starting (the line then); the three views over the window with a pack whose maps are chips; the
      Pack logic and Mixed views' own click into empty space (the builder expects the panel may scroll a little
      there, as the generated map did before its fix: to try, and to fix the same way if so); the generated map
      of a slot with several hundred regions (its size, and how it reads)
- [ ] 0.24.12, known and left: in the generated map a text selection can't be started with the mouse inside the
      map (its presses are taken, so that a click there doesn't scroll the panel); a map with few regions that
      lead nowhere gets a little larger than before (the sample with branches: 5 % more area, narrower and
      taller); the hovered panel gets its outline even when it has no connections; nothing is saved by choosing
      ours for a slot (its PopTracker runs on)
- [ ] The windowed lists (forge pull request #55), in 0.24.12 with a changelog entry: their range routes answered
      on the tracker's native image in the demo (the feed, a slot's checks), and the feed and a slot's Checks tab
      were seen in a browser there. Still to look at, as the point above lists: loading while scrolling far, the
      bar, new events on top keeping the place, the keys, the spoiler's and the logs' lists, a phone's width
- [ ] Open (owner): the events route serves what the tracker keeps in memory (`MAX_EVENTS` = 500 per session, the
  archive's 200 for a finished one), not the whole history in `session_events`; reading older ones from the
  database would be a step of its own
- [ ] 0.24.7's game icons, still to try on live (its section was looked at in a browser on 2026-12-03, in
      DONE.md): a real upload through its file picker with a large picture (shrunk before it is sent), then the
      chip, the feed's line, a locked slot's icon, replace and remove. The user's to do: an upload shows to the
      players
- [ ] 0.24.8 on live (since 2026-12-03, in DONE.md), still to see: the pack's own logic while a slot is being
      played. Two game maps were open on live on 2026-12-03 at 23:34 UTC with nobody playing (in DONE.md: their
      PopTrackers started and connected). To look at when someone plays: a slot's game map with the pack's
      colours changing as items come in, the switch, Follow when the player's game moves on, and the gateway's
      log and memory with a PopTracker of the largest pack running
- [ ] 0.24.8 (the pack's own logic on the map, Follow, the maps' dropdown, the reader's fixes; built and tried,
      in DONE.md), not seen or tried yet:
    - a real pack with a real slot on a built server: the levels as a real game's items come in, the tab its Lua
      switches to when the player's game moves on (the local demo ran a made-up pack; the three real packs ran in
      PopTracker against a stand-in server only), and what a pack of some 500 MB of memory does to the gateway
    - in a browser: the light theme, phone width, a touch screen, the map over the window and full screen with
      the new header, the dropdown with some hundred maps, the status line for "busy" and "failed"
    - found while building, left as it is: a check of a hidden section that has no level of the pack's isn't
      hidden (`PackLogics.kt` takes the level first); a status text is held to one line and may be cut at narrow
      widths (the map dropping to our logic after one failed poll is gone with 0.24.12's Pack logic view)
- [ ] 0.24.11's changelog says a pack with 19 MB of item images makes two sheets of 4.5 MB together: on live each
      of the twelve packs has one sheet (150 KB to 2.8 MB, the largest for the pack that was meant). Find out
      where the two came from (another variant, or a measurement before the images were made smaller) and correct
      the sentence in the next version's changelog notes
- [ ] 0.24.11, not seen or tried yet: a real pack on a slot of its own game (the items turning on as the player
      finds them; only a made-up pack's Lua was seen doing that, the real packs ran on slots of other games); a
      pack whose Lua makes its grid's items (none of the twelve places one in a grid; the made-up pack did); the
      grid in the day theme, on a touch screen (a tap for the note), in full screen, and below the large map in a
      window higher than wide; the Administrator's pack list with the item counts in a browser; a slot still
      locked in a browser (its line; the route's answer is tested); the note's stage name; what a pack's
      `overlay_background` and a negative font size look like; the tracker's restart while the game server
      sleeps (the kept state's items are tested, not seen); more than eight sheets or a pack over the limits
- [ ] 0.24.11, known and left: the grid lies under the map in the panel, and the wheel over the map zooms the map,
      so the panel is scrolled beside the map or by its bar (as since 0.24.10 for what lies under the map); an
      item's picture is shown as PopTracker names it, so an image a pack's Lua builds a path for at run time has
      a picture only if that path is written out somewhere in its Lua; a composed colour effect isn't cut off at
      white between two effects as PopTracker does (differs only for a brightness above 1 followed by another)
- [ ] 0.24.10 on live (since 2026-12-05 13:49 UTC, in DONE.md), not seen or tried yet:
    - with a player awake: a locked slot's key found on live (its PopTracker starting then), and that no
      PopTracker starts for the slots still locked
    - the fitted map over the window and in full screen, at phone width, on a touch screen, day theme; the
      map's line for a locked slot in a browser (its route's answer was seen); the tracker's integration tests
      (compiled, not run)
    - my addition, told to the user, theirs to undo: a locked slot's game map doesn't show the pack's logic
      until its key is found
- [ ] 0.24.9 on live (since 2026-12-04 01:35 UTC, in DONE.md), still to see: it changes what runs there, one
      PopTracker for each of the six slots with a pack as soon as a player wakes the game server, not only for an
      open map. To look at when someone plays:
    - the dashboard: the map mark at the number of those six slots, their counts beside what our logic gave
      before, the greyed last known count once the game server sleeps again
    - a slot whose pack places only part of its checks (211 of 487; 952 of 1338): its count is the pack's for
      those and ours for the rest
- [ ] 0.24.9, not seen or tried yet:
    - a real pack on a built server (the local demo ran the made-up pack again; no real pack was run for this
      version: the reading of a pack and PopTracker's side are 0.24.8's, unchanged)
    - more slots with a pack than the limit: who gets a PopTracker is the order the tracker asks in (by slot),
      and a map opened for a slot without one takes a place from one nobody looks at; in tests only, not on a
      running server
    - several sessions awake at once sharing the limit; a gateway that doesn't answer for long (the tracker
      asks on, one slot after another, five seconds each at most; nothing backs off)
    - in a browser: the light theme, phone width, the warning's pill with the map mark (a slot whose logic's
      rebuild doesn't fit the seed and that has a pack), a finished session's archive
    - found while building, left as it is: while our logic hasn't counted a slot yet (or gave a count without
      its list, an old gateway's answer), the pack's count has only the checks the pack judges; a person's
      total is greyed as soon as one of their pack slots is on its last known count, and green with one live
      pack slot even where our logic doesn't run; in the panel our logic's list was always green, also while
      the logic doesn't run (as before); the hover note of a last known count names the sleeping game server
      also where the gateway just didn't answer
    - my defaults, told to the user on 2026-12-04, theirs to change: available by the pack is *reachable* alone
      (sequence break and inspect don't count; the panel doesn't list those apart); a check the pack has no
      place for, or hides, is judged by our logic; eight PopTrackers at once; the goal's flag stays our logic;
      the map mark is a folded map I drew (four candidates rendered, picked by me, shown to the user in the
      demo's screenshot)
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
- [ ] The map of 0.24.3, not seen yet (the rest was looked at on live on 2026-12-01, in DONE.md): a lock panel
      of several items ("One of these opens what lies behind"); whether a merged box's clusters still read on
      hover (nothing marks where one former group ends); a tap on a touch screen; light; phone width
- [ ] The map still spread out where a slot has very many regions (seen on live on 2026-12-01 with 0.24.3, a slot
      of about 850 regions): its branches stand closer than before, but the map is still several screens wide
      and tall, with long chains of one-location regions a full column each and empty room under them. The
      boxes' and gaps' own measures were not what the user chose that day; to ask again if it is still too much
- [ ] The finishable pill of 0.24.4, not seen yet (built and tested without a browser, in DONE.md; live since
      2026-12-02, where the game server slept and the logic was stopped at the switch, and a summary kept from
      before 0.24.4 has no answer: no pill until a player wakes the session and the logic answers again): the
      hollow flag before a slot's state on the real canvas, light and dark, its tip, the count on a person's
      card, the greyed one while the logic doesn't run; and the logic's answer against a real seed (the tests
      use stand-ins for Archipelago's worlds), with a look into the logic's log for "whether its goal is in reach
      can't be told"
- [ ] Found while building 0.24.4, left alone: the share link's page never learns whether the logic runs, so its
      available pill (and now the finishable one) always shows as current; a slot's panel doesn't take the kept
      available checks after a tracker restart as the dashboard does (empty until the logic's next answer)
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
