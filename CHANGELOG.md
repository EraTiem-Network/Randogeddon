# Changelog

Versions are `0.<phase>.<step>` ([Semantic Versioning](https://semver.org/)): the phase as in `.docs/TODO.md`, the step
its PR; a follow-up gets a fourth number. Each is a signed tag `v<version>` and a pre-release with its part of this file
as the notes; Randogeddon Bridge's builds go to Artifact Keeper. The players' short version is in `.docs/discord/`.

## Phase 27: What Phase 24 Left
What is stored moves into the database, out of the folders; then what else was left open.

### 0.27.23: Shorter Ways
Added:
- The names in the generated map can be marked and copied; beside them a drag still moves the map.
- The mark shows while the app loads, if that takes longer than a moment.

Changed:
- Where a generated map is wider than a window, regions that only lead on to one other stand below each other, as far as
  that leaves the least to scroll. Long chains gain most: Super Mario World's map took 9600 by 900 pixels, now 1800 by
  2100.
- In the Blocked check's picture, many lines to checks that several items share are faint until they are on the way
  shown. What is kept or pointed at stands out from the other checks on its way.

Fixed:
- A release or collect from the management panel made a slot look online, by the items it found for itself (after
  a collect as far as the spoiler log says where they lie).
- A finished slot could still show available checks: locations that only the logic's rebuild of its world has were
  counted, and can never be checked.
- A goal was hard to find in the feed where a collect and a release came with it, up to a thousand lines further down.
  The release's line says it too now.

### 0.27.22: Each to Its Own
Security:
- A running session's game server and logic load only its own games' APWorlds. Before, both came from a process that had
  loaded all of them.
- The browser takes no inline styles any more but one of SvelteKit's, named by its hash.

Changed:
- A new session has all Plando kinds on, items too.
- The ways to get hints are explained in a table, as release and collect are.
- In a slot's form, *About this game* is a button beside *Game*, and the games to pick show their names alone. What an
  option does is in the ⓘ beside its name.
- A number left to chance is drawn between two ends, set on a slider with two knobs or as numbers.
- Progression Balancing offers 0, 1, 50 and 99 instead of its names.
- A new or removed APWorld no longer restarts anything, and a session on an older APWorld starts its logic as fast as
  the others.
- The live sessions are read from the database once at each refresh instead of four times.

Fixed:
- The spoiler log's page left out what a game writes at the log's end, what nothing in the seed reaches, and lines
  without a colon. They were only in the full text.
- A slider shows again how far it is set: the part up to its knob had no colour.

### 0.27.21: A Second Look
Fixed, found by going through the web app on a phone and a desktop, light and dark, in both languages:
- A spoiler log opened by its link kept "Connecting to the tracker…" in the top card.
- The login options were asked for on every page load: after many reloads the server refused, and the login had no way
  to a forgotten password. They are asked for when the login shows, and an error takes nothing away.
- In light mode small coloured text (pills, games' initials, slot tags, warnings) was too pale, in dark mode a red
  button's text.
- On a phone *Your account* was wider than the screen, the slot's and the person's numbers were cut off, and the info
  marks and small buttons were hard to hit. What comes in from the side no longer widens the page.
- In the cheats' list a click counts on the whole row, not only on the name.
- A game's description broke its lines where its code does.
- The management panel said that no session is running when none of the running ones was the viewer's to manage.

### 0.27.20: Missing ROMs
Added:
- A game that Archipelago can't generate because the server lacks its ROM is marked: on the games' pages, under
  *Archipelago* in the management panel, and in a slot's setup, where it can't be picked. A YAML of it is refused when
  it is added instead of when the session is generated. Only the game's own check counts: most games with a ROM generate
  without it.

Fixed:
- A full *Blocked check* ended without an answer when the tracker lost its connection to the game server for a moment.
  It now goes on, and its answer is shown.

### 0.27.19: Own Hints
Added:
- *Own picks*, a third way to get hints beside points and none, chosen when a session is created: each player picks items
  their slots need and learns which slot holds them, not where. 2 open at a time per player by default; an item found
  frees its hint. Session-Managers can change the number later.
- Who is added to a session put together online agrees or declines first. Who is invited by mail does so at the sign-up;
  declining makes no account.
- A slot's YAML view is the game's own template with the options set in the form. The form shows what an uploaded or
  edited YAML sets, and writes changes into it instead of replacing it.

Changed:
- A locked slot opens the moment its key is found, without the second the tracker waited before.
- *Together online*: the session's settings are laid out anew, the slots grouped by player. *Add a slot* and *Only
  manage* are as large as *Lock in*, and questions show beside the button that asks them.
- A slot's number options are a slider with a number field.
- The gateway's and the minecraft service's containers have a read-only root. The gateway's working copies are in two
  new volumes (`gateway-work`, `gateway-tmp`).

Schema 42 (`draft_people`: `confirmed`, `added_by`; `session_drafts.declined`).

### 0.27.18: Creating a Session Together
Added:
- A session can be put together online (*Together online* in *New session*): people are added or invited, each sets up
  their slots on the website and locks in, and a Session-Manager generates it once everyone has.
- A slot's options as a form, from its game's world: presets, search, only what was changed. Or as a YAML, written there
  or uploaded.
- Whoever starts it sets what the players see of each other's slots, how many each may add, and whether they play too.
- Session-Managers can add, edit and remove anyone's slots, lock in for someone, and make others Session-Manager. The
  session's settings are shared between them.
- The sessions' page shows the ones being put together.

Schema 41 (`session_drafts`, `draft_people`, `draft_slots`).

### 0.27.17: Several Versions at Once
Added:
- A replaced APWorld is kept, in the database and the library's dump. The sessions generated with it stay on it: their
  logic, Blocked check and spoiler log go on after an update. Uploading the exact file an older session was generated
  with brings its logic back.
- A new session can pick an older version of a game's APWorld (*APWorld versions*).
- *Archipelago* lists the older versions with the sessions using them; an unused one can be deleted.
- The gateway's image can hold several Archipelago releases, each with its own Python packages (`AP_OLDER`). Today it
  is 0.6.8 alone.

Changed:
- An APWorld taken out of the library while a session uses it is kept as an older version.

### 0.27.16: Sessions Kept Apart
Added:
- Every process of Archipelago's (game servers, generations, logic, PopTracker, the small scripts) is shut in before any
  APWorld's code runs: it reaches its own session's files, no other process, and only the network its work needs. Full on
  Linux 6.12; the gateway's log says what an older kernel leaves open.
- The panel says of a tracker pack's variant when it doesn't follow Archipelago.

Changed:
- A generation has no network, unless a slot plays Final Fantasy Mystic Quest: its world asks a web service for shuffled
  maps.
- The sessions' page titles each card with the session's name.
- World Locks is a sealed `.apworld` in the image; the seeds made with it keep their hash.
- Archipelago's `host.yaml` is only read, no longer written again at each run.

Fixed:
- PopTracker isn't started over and over for a pack that can't connect to Archipelago; the map says so and is coloured
  by the session's logic.

### 0.27.15: Small Points
Schema 40 (`nightly_dump`).

Added:
- A Blocked check that is resolved fully can be stopped (*Stop*), by everyone who may ask; the logic ends its work on it.
- Share links show a slot's map, item grid and pack logic from its game's tracker pack.
- The Management panel tells Administrators when the server's nightly backup failed, or none ran for a day and a half.
- `publish-bridge.sh` makes the release on the forge too (`FORGE_URL`, `FORGE_REPOSITORY`, `forge-release.token`), and
  waits until the tag is on GitHub.

Changed:
- A tracker pack may be up to 96 MB (was 64).
- A question to a session's logic that waited too long for its turn isn't asked any more.

### 0.27.14: A Page per Game
Schema 39 (`game_links`).

Added:
- The games (the book in the top card, `#/games`): every game of the newest release with its links, what it is, its
  setup guides, its options and its YAML template with its presets, all from its world itself, and how to take part.
- A game with an APWorld of its own: the APWorld to download.
- Administrators can add links to a game's page.

Changed:
- A session's management is in tabs below its state and control: *People and slots*, *Cheats*, *Blocked check*, *Logic
  and files* (with the number of things that went wrong there) and *Console and logs*, each with its own address.
- A slot's panel glides to its new size when its tab changes.
- `games` is no session ID any more.

### 0.27.13: Unlocked, Done, Released
Added:
- When a slot is unlocked, reaches its goal, is complete or is released, its card shows an effect and a banner at the
  top says so, by a share link too: at once on an open page, else at the next visit (more than three in one banner). A
  browser's first visit of a session shows none.
- A sound with it, on at first; the banner and *Your account* turn it off (kept in the browser).
- Received and sent items as two values each, all and progression, also in the Overview.
- The spoiler log's *Everything* also marks what isn't checked yet, follows the session live, and names the slots a World
  Key opens.

Changed:
- Motion is slower everywhere, and a page's load comes in more parts, one after the other.

Fixed:
- The spoiler log showed nothing as checked once a session had ended or while its tracker was still reconnecting.
- A share link showed the available and finishable counts as current while the logic didn't run. It gets only the logic's
  status now, no longer why it failed.
- A slot's panel had no available checks after a tracker restart until the logic's next answer: it shows the last known.

### 0.27.12: Avatars, Tabs and Motion
Schema 38 (`avatars`, `avatar_blocks`). A fourth image, `moderator`; `deploy.sh` makes its `MODERATOR_KEY`.

Added:
- Avatars: everyone can upload a picture in their settings and crop it. It shows wherever the initial did, by a share
  link only for its session's players.
- Every avatar is checked before anyone sees it, on the server itself, by the `moderator` container (two models, no way
  out of its network): nudity, hate symbols, violence, drugs, self-harm. Only a new 256 px picture without metadata is
  kept. Without the moderator no avatar is taken.
- Administrators can remove an account's avatar and keep it from uploading.
- Motion: the page builds up when it loads; views, tabs, dialogs, popups, notices, feed lines and player cards move when
  they change. None with the system's reduced motion.

Changed:
- The management panel has two tabs, *Session Management* and *General*; *General* has a tab per section (*Users*,
  *Server*, *Archipelago*, *Game icons*, *Tracker packs*), each with its own address (`#/manage/+general/…`).
- A closed dialog gives the focus back to what opened it.

Fixed:
- On a phone, the share link's line in *People* was squeezed and the APWorlds' search ran out of the page.

### 0.27.11: The Finale for Every Finished Session
No schema change.

Changed:
- The finishing animation comes whenever every slot was done (at its goal or released), also with checks left; before,
  only at 100 %. Whether a session counts as ended or paused, and can be reopened, stays with the 100 %.

### 0.27.10: The Finale and the Replay
No schema change.

Added:
- A finished session can be played again by itself (*Replay* in the finish banner): as an orbit, a race or the
  dashboard, in 1, 3 or 10 minutes, with a timeline to jump on; pauses of more than two minutes are shortened. For
  everyone who sees the dashboard, by a share link too (`GET /api/sessions/{id}/replay`, `/api/watch/{token}/replay`).
- A session that was completed ends with an animation: the logo falls in as a meteor, then the session's numbers. It
  comes by itself once in each browser, then by *Finale* in the banner. Without movement where the system asks for that.
- The share link's page has the finish banner, also with the countdown before the end.

Fixed:
- A tracker pack's file could be read twice when asked for just as its first reading ended.

### 0.27.9: The Sessions' Files in a Dump of Their Own
No schema change.

Changed:
- The sessions' files and saves are in a dump of their own, `randogeddon-sessions-<state>.sql.gz`, made only when one
  changed: the daily dump is about a third of its size. A restore needs all three (`OPERATIONS.md`).
- The last line of a dump names the library's and the sessions' dump that belong to it.

### 0.27.8: The Blocked Check Finds the Nearest Way First
No schema change.

Changed:
- The Blocked check works out only the nearest way, which is what it shows: the one with the fewest items, however deep.
  Before, it worked out the whole tree, eight checks deep, while the session's available checks waited. *Show every way*
  asks for the whole tree, also with an answer already there.
- It finds nearer ways than before in some cases: a check's chain was cut where it was first come to.
- What a check waits for is tried in groups of items instead of one by one, so *show every way* and *resolve fully* are
  faster too.

### 0.27.7: The Whole Feed, Minecraft Awake, the Players Sorted
Schema 37. A session from before gets its older feed lines once, from its events, when its game server next runs.

Added:
- The live feed goes back to the session's start, with its filters and search, also for a sleeping or finished session
  and by a share link: its lines are in the database (`feed_lines`), no longer only the last 500.
- The dashboard's players can also be sorted by slot name and by slot progress, and a button shows oneself first. Both
  are kept in the browser.
- *Minecraft sleeps after* in the Administrators' settings: a hosted Minecraft server stops after so many minutes
  without a player, 5 by default (before: the game servers' time).

Fixed:
- Players on a hosted Minecraft server keep their session's game server awake.
- A Minecraft server that takes its time to stop is asked and logged once, not every three seconds; one that just
  started isn't stopped before its player could join.

### 0.27.6: The Tracker without Folders
Schema 36. **`TOTP_KEY` is required now**: without it compose stops before anything is switched. An installation without
one has a key file in the volume `randogeddon_tracker-state`: put its content into `.env` (`OPERATIONS.md`).

Changed:
- The tracker reads the prepared tracker packs and their images from the database, where the gateway puts each once it
  is prepared; its first start brings the ones that are there. They are in no dump: the gateway has them.
- The tracker has no `data/` and no state volume any more, so it writes nothing outside the database.

Removed:
- The take-over of the game icons in `data/gameicons` (from before 0.27.1: start 0.27.5 once first) and of the tracker's
  files of before 0.19.10 (a release from 0.19.10 to 0.27.5 first).

### 0.27.5: The APWorlds and Tracker Packs in the Database
Schema 35. The gateway's first start takes `data/apworlds/` and `data/trackerpacks/` over.

Changed:
- The uploaded APWorlds and tracker packs are in the database, their folders are working copies: what is missing or
  differs there is put back at the gateway's start. Of a pack its zip, game, variant and use are kept; its maps and
  images are made from the zip again. Files in `custom_worlds/` stay outside.
- An upload, a setting or a removal the database doesn't take is refused with the reason, and nothing changes.
- They have a dump of their own, `randogeddon-library-<state>.sql.gz`, made only when an APWorld or pack changed: the
  daily dump stays small. A restore needs both (`OPERATIONS.md`).

### 0.27.4: The Saves in the Database
Schema 34. The gateway's first start takes the saves of `data/sessions/` over.

Changed:
- A session's save (`AP_<seed>.apsave`) is in the database too, so in every dump: kept every 5 minutes while its game
  server runs, if it changed, and when it ends. A save that is cut off or damaged never replaces the one kept.
- Before each start of a game server the newer save counts. The folder has none: the database's is written there, or the
  game server doesn't start, as it would begin a new game. The folder's is the older one: it is set aside as
  `<save>.older`.
- Deleting a save in the folder therefore no longer starts a session over: it comes back.

### 0.27.3: A Session's Files in the Database
Schema 33. The gateway's first start takes the files of `data/sessions/` over; the folders stay as working copies.

Changed:
- A session's seed, spoiler log, YAMLs and `room.json` are in the database (`session_files`, in parts of 1 MB), so in
  every dump. The gateway keeps each as it writes it; at its start it puts back what a folder misses or has differently
  and takes over what only the folder has. The saves are still only in the folder.
- A deleted session that was to be kept keeps them there too, as `old/<id>-<time>`.
- The tracker reads `room.json` from the database, not from the gateway's folder. The gateway's database role may write
  these two tables.
- A finished slot is one step more in the percentages of slots, players and sessions: 100 % are all checks and all
  slots finished. A session with every check but not every goal is therefore paused, not ended, and can be reopened. A
  released slot counts as finished.

### 0.27.2: Done Means the Goal, and When Someone Was Last There
No schema change.

Added:
- The live feed and a player's recent activity have a date where another day begins.
- A slot shows how long ago its last check and, offline, its last connection were; a player their last connection.
- The top card's session switch for an Administrator with at most one session of their own too: theirs first, then the
  others. *All sessions* then lists them instead of going back to their own.

Changed:
- *Complete* needs the goal: a slot with every check done but no goal stays online or idle and doesn't count as
  finished.
- This changelog is condensed: about a quarter of its former length.

Fixed:
- A slot was shown as *released* although only its goal had released it: with many checks the automatic release takes
  longer than the 5 seconds the tracker allowed. With release mode `auto` a release after the goal is always that one.

### 0.27.1: Icons in the Database
Schema 32. The tracker's first start takes the icons of `data/gameicons` over; the folder isn't used any more.

Changed:
- The games' icons are in the database, so in every backup, and the tracker's own: they work while the gateway is away.
- A deleted session's files are deleted with it, a running one's too. Only where its auto-deletion is disabled do its
  seed and save stay in `data/old/`; the question before deleting says which it is.

Removed:
- The internal API's `/internal/gameicons`.

## Phase 26: Rewrite the Server
The gateway and the tracker in Elixir, for shorter builds and less memory than GraalVM's native images; Python only
where Archipelago's own code is needed.

### 0.26.32: A Quick Stop, an Emergency Login
No schema change.

- Added: `randogeddon admins --login <person>` also works with single sign-on, for when Authentik is away. Its link lets
  an Administrator act as one for a day; it works once, for 15 minutes, and each use is a warning in the tracker's log.
- Fixed: the tracker stops at once; it waited up to 30 s for open live streams, which made every update slower.
- Fixed: the tracker packs' help said that a pack's own logic is never used; it is, since 0.24.8.

### 0.26.31: Without Kotlin
No schema change.

- Removed: the Kotlin tracker, gateway and shared library, and Gradle. Building needs no JDK or Maven mirror any more;
  `RANDOGEDDON_MAVEN`, `RANDOGEDDON_MAVEN_NAME` and `GRADLE_INIT_SCRIPT` can go from `.env` and `deploy.env`.
- Changed: `kotlin.Dockerfile` is the `Dockerfile`, the images' start scripts are in `docker/`, and `elixir/VERSION` is
  the only place of the version.

### 0.26.30: The maps and the Blocked check in TypeScript
No schema change.

- The maps, the pack's items and the Blocked check in TypeScript, the last of five steps: the web app uses no Kotlin any
  more. Its JavaScript is 308 KB compressed instead of 606.

### 0.26.29: The Session-Management panel in TypeScript
No schema change.

- The Session-Management panel, the cheats and a new session in TypeScript instead of Kotlin (fourth of five steps).

### 0.26.28.1: Mint 1.12.2
No schema change. 0.26.28 was tagged but not published.

- Security: Mint 1.12.2 in the gateway and the tracker (EEF-CVE-2026-155482, medium: a malicious server's endless
  `content-length` could keep the asking side's processor busy).

### 0.26.28: A session's dashboard and the spoiler log in TypeScript
No schema change. Tagged but not published.

- The dashboard, the Watch page, the feed, the Watchers, *Your connection* and the spoiler log's page in TypeScript
  instead of Kotlin (third of five steps).

### 0.26.27: The login, the account and the Administrators' sections in TypeScript
No schema change.

- The login, the sessions' page, *Your account* and the Administrators' sections in TypeScript instead of Kotlin (second
  of five steps).

### 0.26.26: The web app's texts and themes in TypeScript
No schema change.

- The web app's texts, themes and number and time formats in TypeScript instead of Kotlin (first of five steps); the
  download is about 38 KB larger until the last step.
- Building the web app needs Node.js 22.18 or newer.

### 0.26.25: The tracker's image is the Elixir one
No schema change: the Elixir tracker takes over the Kotlin one's database (version 31); a rollback to 0.26.24 works.

- The tracker's image holds the Elixir tracker. Settings, API and the host's commands stay the same; everyone stays
  logged in.
- The images build without GraalVM, so no 8 GB of RAM needed any more. `NATIVE_MARCH`, `NATIVE_MAX_HEAP` and
  `NATIVE_OPTIMIZATION` are gone from `.env`.
- The tracker needs more memory: about 350 MB instead of about 150 with two running sessions.

### 0.26.24: The Elixir tracker's last missing parts: the bridge's info, the host's commands, the gateway's role
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: `GET /bridge/info`, the host's commands (`randogeddon admins`, `logins`, `sessions`, `slots`),
  and the gateway's database role, brought back to exactly its rights at each start.

### 0.26.23: The Elixir tracker's Blocked check, tracker packs and game icons
No schema change. The tracker stays the Kotlin one.

- Fixed, in both trackers: a game's icon above about 190 KB was refused although up to 4 MB are allowed.
- In the Elixir tracker: the Blocked check, the tracker packs and the games' icons.

### 0.26.22: The Elixir tracker's first full demo, and what the dashboard missed in it
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: the long lists by ranges, the connection with the slots' passwords, the slots' files, the
  choice of the logic that counts available checks, and less memory for each viewer.

### 0.26.21: The Elixir tracker's spoiler log, cheats and support
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: the spoiler log, the cheats and the support's help.

### 0.26.20: The Elixir tracker's session admin
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: new sessions, a session's management, the admin panel's sessions, versions, settings, APWorlds
  and tracker packs, and the regular clean-ups.
- It reads the players' YAMLs with a reader of our own, which refuses what it doesn't know.

### 0.26.19.1: Compressed toward the game server again
No schema change.

- Fixed: players were told at every join that their client doesn't support compressed connections; the gateway's own
  connection to the game server is compressed again (on live it wasn't since 0.26.12).

### 0.26.19: The Elixir tracker's live sessions
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: the live sessions, the archives of finished ones, and the dashboard for members and by share
  link, also as a live stream.

### 0.26.18.1: Plug 1.21.0
No schema change. 0.26.18 was tagged but not published.

- Security: Plug 1.21.0 in the gateway and the tracker (EEF-CVE-2026-155471, low: uploaded files were readable by the
  machine's other users while the request ran).

### 0.26.18: The Elixir tracker's session state and connection
No schema change. Tagged but not published; the tracker stays the Kotlin one.

- In the Elixir tracker: a session's state and the tracker's connection to its game server.

### 0.26.17.1: docutils 0.23.1
No schema change. 0.26.17 was tagged but not published.

- Security: docutils 0.23.1 in the gateway's image (TeX injection in its LaTeX writer, unescaped alt text in its HTML
  writers).
- Pillow 13.0.0's advisory (ImageMath's integer division can stop the process) is ignored in `osv-scanner.toml` until
  2027-02-22: it has no fix yet, and nothing in the image calls ImageMath.

### 0.26.17: The Elixir tracker's sessions and their people
No schema change. Tagged but not published; the tracker stays the Kotlin one.

- In the Elixir tracker: the sessions' stores, the client for the gateway, the game server and session limits, a
  session's people and its share links.

### 0.26.16: The Elixir tracker's login and account routes
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: the login and account routes with the same paths, cookies and JSON, the request guards and the
  rate limits.

### 0.26.15: The Elixir tracker's accounts
No schema change. The images don't change (the tracker stays the Kotlin one).

- In the Elixir tracker: accounts, passwords, two-factor login, invitations, mail, bridge keys and single sign-on.
  Password hashes work in both trackers.

### 0.26.14: The Elixir tracker's foundation
No schema change. The images don't change (the tracker stays the Kotlin one until its switch).

- The Elixir tracker (`elixir/apps/tracker`), built beside the Kotlin one: its start with every setting, `/healthz` and
  the web app's files.
- The schema by Ecto migrations, numbered as Flyway's (1 to 31). A Flyway database is handed over once; a failed Flyway
  migration or a version past the tracker's own stops the start.

### 0.26.13: Moving base images, a quiet database wait
No schema change.

- Every base image is taken by a moving tag alone, without a digest (the measurement's Playwright keeps its release
  tag); `scripts/base-images.sh` is gone.
- The gateway's start waits for the database without errors in its log; if that runs out, its error names the reason.

### 0.26.12: A smaller gateway image
No schema change.

- The gateway image is about 220 MB smaller (802 MB): its `libgbm1` is built without the Mesa backend, which PopTracker
  doesn't need.

### 0.26.11: The switch: the gateway is the Elixir one
No schema change. A rollback is a switch back to 0.26.10.

- The gateway image runs the Elixir gateway instead of the Kotlin one, on Debian 13; its API, relay and settings stay
  the same.
- Two zygotes per Archipelago release (game servers and logic), started again after an APWorld change.
- `scripts/audit.sh` audits the Elixir gateway's packages instead of the Kotlin one's.

### 0.26.10: The Elixir gateway's Minecraft
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- In the Elixir gateway: the Minecraft Dig slots' servers and the tunnel to them through the relay.

### 0.26.9: The Elixir gateway's PopTracker
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- In the Elixir gateway: the tracker packs' own logic from PopTracker, one per slot looked at, a limited number at once.

### 0.26.8: The Elixir gateway's logic, forked from a zygote of its own
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- In the Elixir gateway: each session's logic, forked from a zygote, so Archipelago and its worlds are loaded once per
  release instead of once per session. Only for seeds generated here since 0.19.3, as before.

### 0.26.7: The Elixir gateway's APWorlds, game icons and tracker packs
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- In the Elixir gateway: the APWorld library, the game icons and the tracker packs.

### 0.26.6: The Elixir gateway's generation and seeds; the minecraft image's name
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- Changed: the minecraft image is named `minecraft-dig-1.19.4-archipelago` in the registry; the compose service is still
  `minecraft`. A switch or rollback to an older version still pulls `minecraft`.
- In the Elixir gateway: the generator (at most `GENERATIONS_AT_ONCE` together, the rest waiting in turn), the spoiler
  log's completion and uploaded seeds.

### 0.26.5: The Elixir gateway's relay
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- In the Elixir gateway: the relay with its password check, locked slots, connection limits and waking of sleeping game
  servers.
- Limit: a client's message may be 1 MiB; a compressed one may unpack to about 25 MiB before it is closed, where Kotlin
  stopped at 1 MiB.

### 0.26.4: Game servers forked from a zygote
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- `archipelago/zygote.py`: one process per Archipelago release loads MultiServer and the worlds once and forks each game
  server from that. If it crashes, its game servers keep running.
- In the Elixir gateway: each session's game server with its sleep, console, log and restart after a crash.

### 0.26.3: The Elixir gateway's files and processes
No schema change. The Elixir gateway is still built beside the Kotlin one and not started.

- In the Elixir gateway: session folders handled by a small C program that never follows a symbolic link, Archipelago's
  processes run as its own user without the gateway's secrets, and the seed files.

### 0.26.2.2: The Elixir stage takes a fix's version
No schema change. 0.26.2 in images: nothing of 0.26.2 or 0.26.2.1 was published.

- Fixed: the Elixir gateway's build stopped at a version with a fourth part.

### 0.26.2.1: The images build again
No schema change. Never published: its release stopped in the build, as 0.26.2's did.

- Fixed: the images' build missed the folder `contract/`.

### 0.26.2: The Elixir gateway's foundation
No schema change. Never published; the Kotlin gateway stays the one in use until a later version.

- `elixir/`, the server in Elixir: the gateway's configuration from the same environment variables, its database and the
  frame of its internal API. The image build checks it, the audit reads its packages.
- Fixed: `scripts/measure.sh` didn't run since 0.25.10.

### 0.26.1: The old web app deleted
No schema change.

- Removed: the old web app (`webApp/`, Compose Multiplatform on Kotlin/Wasm), out of the build since 0.25.10.

## Phase 25: The New Web App
The web app made new in SvelteKit with TypeScript instead of Compose Multiplatform (Kotlin/Wasm), with the same look.
Updating from Phase 24: no migration (schema 31 throughout); since 0.25.10 the tracker's image sets only `WEB_DIR`.

### 0.25.11: The new session's ID beside its label at a phone's width
No schema change.

- Fixed: at a phone's width the new session's *Session ID* field stays beside its label again.

### 0.25.10: The new web app in the old one's place
No schema change.

- The website at `/` is the new web app; `/next` leads to `/`, and old links and bookmarks keep working.
- Installable and opening offline as the old one; an app installed from the old website takes the new one by itself.
- Every page gets the new app's content policy, without WebAssembly. Single sign-on no longer takes `?to=next`.
- The old web app is out of the build and stays as an archive (`webApp/`); `WEB_NEXT_DIR` is gone.

### 0.25.9: The Administrator's sections and a new session in the new web app
No schema change. The old app at `/` stays until 0.25.10.

- Added, in the new web app: a new session from YAMLs or an Administrator's uploaded seed, with players, locks, options
  and the generation's progress and log.
- Added, in the new web app: the Administrator's sections (users and settings for everyone, APWorlds, game icons,
  tracker packs, versions).
- Fixed: the new web app's text fields and page buttons were slightly taller than the old app's.

### 0.25.8: The Session-Management panel's actions, the cheats and the Blocked check in the new web app
No schema change. A new session and the Administrator's sections are still in the old app at `/`.

- Added, in the new web app: the panel's actions (session, game server, console, people, share link, slots, spoiler log,
  logic, Minecraft servers), the cheats and the Blocked check with its picture.
- Fixed: the new web app's buttons were 3 px taller than the old app's.
- Fixed: the page could break when Escape closed a dropdown.

### 0.25.7: The spoiler log and the Session-Management panel in the new web app
No schema change. The old app at `/` is still the one to use.

Added, in the new web app:
- A session's spoiler log with its tabs *Everything*, *Playthrough*, *Paths* and *Text*, its filters and searches; a
  running session's log warns first.
- The Session-Management panel, read-only for now.

Fixed, in the new web app:
- Switching the theme, the font or light and dark stuttered on a large session's dashboard.
- On a phone the headline was cut off at the top, and a long subtitle widened the page.

### 0.25.6: A session's dashboard in the new web app
No schema change. The old app at `/` is still the one to use.

Added, in the new web app:
- A session's dashboard for whoever is logged in: notices, the finish banner, tiles, players, hints, the live feed (also
  pinned as a window), the session's summary in the top card and the games' uploaded icons.
- *Your connection* with the slot's files and Randogeddon Bridge, and the *Watchers* card with the share link.
- The slot panel's *Map* tab: the pack's and the generated map, *Follow*, the pack's item grid, up to full screen.

Fixed:
- The new web app loaded itself again at every move from page to page.

### 0.25.5: The login, the top card, the sessions' page and Your account in the new web app
No schema change. The old app at `/` is still the one to use.

- Added, in the new web app: the login with two-factor, sign-up, password reset and single sign-on; the top card; the
  sessions' page; *Your account*.
- Changed: `GET /api/login/oidc?to=next` brings a login through the provider back to `/next/`; anything else to `/`.

### 0.25.4: The share link's page in the new web app
No schema change. The links given out still open the old app's page.

- Added: the share link's page in the new web app at `/next/#/watch/<token>`, live and read-only as the old one; its
  *Map* tab comes later.

### 0.25.3.1: The new web app on SvelteKit 3
No schema change.

- Security: SvelteKit 3 (`@sveltejs/kit` 3.5.3) instead of 2.70.4, which has four known vulnerabilities
  (GHSA-27mw-82g8-phjj, GHSA-3r8g-jcqq-3p5j, GHSA-6cf5-gc4q-fm3x, GHSA-pfhg-q3qv-9q6r) and a fifth through `cookie`
  0.6.0 (GHSA-pxg6-pf52-xh8x).
- Building the new app needs Node 22.17 at least.

### 0.25.3: The new web app's foundation at /next/
No schema change. The old web app is frozen until the new one takes its place.

- Added: the new web app in SvelteKit with TypeScript, served at `/next/` beside the old app, so far its themes and base
  parts, with a content policy of its own.
- `scripts/audit.sh` looks up its npm packages too.

### 0.25.2.1: The live switch checks the Minecraft host's port without bash; watchers by link choose their theme
No schema change.

- Fixed: whoever watches by a share link can choose the theme and light, dark or automatic; it is kept in the browser.
- Fixed: `scripts/deploy.sh` stopped at 0.25.2 with "The minecraft doesn't accept connections on its port 8002" although
  the host was healthy: the check needed `bash`, which its image no longer has.

### 0.25.2: The bridge copies the slot's name and 127.0.0.1; postgres and Java by their labels
No schema change.

- Added: the bridge's page copies the slot's name, and `127.0.0.1:{port}` besides `localhost:{port}`, for computers that
  take `localhost` as the IPv6 address.
- Changed: postgres and the Minecraft servers' Java follow moving labels (`postgres:18-alpine`,
  `eclipse-temurin:17-jre-alpine`) instead of a digest; the Minecraft image is about 90 MB smaller.

### 0.25.1: The audit passes again: orjson's advisories accepted, the bridge on Go 1.27.5
No schema change.

- Security: the bridge is built with Go 1.27.5, which fixes four vulnerabilities in the standard library
  (GO-2026-7038, GO-2026-7049, GO-2026-7051, GO-2026-7052).
- Security: orjson's advisories (PYSEC-2026-4403, PYSEC-2026-4405, PYSEC-2026-4406) are accepted in `osv-scanner.toml`
  until 2027-01-31: no fix yet, and only six worlds use it, to read their own bundled data.

## Phase 24: What Was Noted for Later
Lockageddon in place of World Locks, the games' maps, logic and items from PopTracker packs, game icons, windowed
lists, the Blocked check, cheats for several at once. Migrations run by themselves (schema 31 since 0.24.18).

### 0.24.22: The slot panel's counts follow its filter
No schema change; only the web app changes.
- With a filter on the Checks or Transported items tab, each list's heading counts what the filter finds.

### 0.24.21: A cheat for a location whose name ends in a space; a cheat no longer makes a slot look online
No schema change; only the tracker changes. It needs the gateway of 0.24.20 or later.
- A cheat for a location or item whose name ends in a space is no longer refused.
- A location cheat no longer makes its slot look online or changes its last activity. A release from the panel still
  does.

### 0.24.20: A cheat for many locations no longer holds the game server; marking text no longer scrolls the page
No schema change. Update tracker and gateway together (new console command `/send_locations <slot> <ID> ...`).
- A cheat for hundreds of locations no longer holds the game server for minutes: up to 200 go in one command.
- Marking text no longer scrolls the page. A selection dragged past the window's edge doesn't scroll it either; the
  mouse wheel does.

### 0.24.19: The Blocked check's picture routes its lines; Randogeddon's mark; a cheat lists the available locations; the spoiler log's lists load again
No schema change. Web app and tracker belong together for the cheats' new switch; Randogeddon Bridge has a new build.

Added:
- Randogeddon's mark, a die falling like a meteor: in the web app, the README and Randogeddon Bridge, as tab and
  program icon; its files are in `logo/`.
- Cheats, "Check a location": a switch "available" lists only the locations the logic can reach right now.

Changed:
- The Blocked check's picture draws level and upright lines around panels and items; lines to one check run together.
- A list whose loading failed or was cut off asks again by itself.
- Discord is told of a version when the live server runs it, not at publishing: `scripts/discord-changelog.sh --live
  <version>` posts every version not posted yet (state in `DISCORD_CHANGELOG_STATE`); never at a rollback or edge.

Fixed:
- The spoiler log's "Placements" and "Paths" load again (broken since 0.24.12).

### 0.24.18: A Blocked check answer resolved fully; a cheat for several items or locations at once
Schema 31 (the cheat log keeps each pick; migrated at the tracker's start). Web app, tracker and gateway belong
together.

Added:
- Blocked check: a tick "resolve fully" follows the chain to its end instead of eight checks deep. It may take up to 5
  minutes, one at a time a session; at most 1000 boxes and 2000 lines.
- Cheats take several items (up to 99 copies each) or locations at once, at most 500 picks. One pick that can't be
  given refuses all; a cheat is one entry in the log and one line in the feed.
- Releases post a short changelog to Discord (`discord/CHANGELOG.en.md`, `.de.md`): `DISCORD_CHANGELOG_WEBHOOK`,
  `DISCORD_CHANGELOG_POST_EN`, `DISCORD_CHANGELOG_POST_DE`. With them, a version without a summary isn't published.

Changed:
- A Blocked check answer has each check once, with every way running to it.
- The Blocked check's picture releases its kept checks as one cheat.

### 0.24.17: The checks kept in the Blocked check's picture can be released
No schema change. Web app and tracker belong together.
- "Release N checks" in the Blocked check's picture checks the kept ones as cheats, after asking once more; each is
  logged and shown in the feed.

### 0.24.16: The Blocked check's picture has the map's sizes: over the whole window and in full screen
No schema change; only the web app changes.
- The Blocked check's picture can be shown over the whole window and in full screen, as the map can.

### 0.24.15: A PopTracker asks nothing on its console any more: no pack update question without end
No schema change; only the gateway changes.
- A slot's PopTracker no longer hangs on a pack update question: it can't look for updates any more.
- A PopTracker that asks a question on its console even so is ended and counts as failed, with a line in the log.

### 0.24.14: Our own connections aren't announced in the players' clients; a PopTracker that keeps failing waits; Blocked check for a check or an item, as a picture
No schema change. Web app, tracker and gateway belong together.

Added:
- The Blocked check asks about a check or an item: where the item's copies still to come lie and what blocks them.
- Its answer as a picture: slots as panels, items between them, reachable checks green; the text stays available.
- Why a PopTracker failed is in the gateway's log, with its last 40 lines of output.

Changed:
- A PopTracker has 2 minutes to answer (15 seconds before); one that reports no state for 2 minutes has failed.
- The short chain follows the nearest way.

Fixed:
- Players' text clients no longer get join, leave or tags lines for Randogeddon's own connections.
- A failing PopTracker waits 1 minute before its next start, twice as long with each failure, up to 30 minutes.

### 0.24.13: What blocks a check; the generated map uses its empty space
No schema change. Gateway and tracker belong together.
- **Blocked check** in the Session-Management panel and in Support's view: what an open check waits for across the
  slots, as a chain down to something reachable. Not for players. The first lookup in a session asks first, as it
  tells where items lie; each is noted in the tracker's log. It needs the game server awake.
- The generated map uses its empty space (a large one is about half as tall), and the box under the pointer and
  pinned ones show their tree lines strongly.

### 0.24.12: Windowed lists; a slot's choice of available checks; the map's three views; the generated map in parent panels
No schema change. Web app and tracker belong together.

Added:
- All paged lists are now windowed lists that load while scrolling; the page arrows are gone.
- *Available by* Pack or Ours: a slot's players, Session-Managers and Administrators choose whose logic counts its
  available checks, for everyone; the pack's by default.
- The generated map shows the other connections of a panel on hover or click, or all at once by a button.

Changed:
- The Map tab has three views: **Generated**, **Mixed** (the game's map by the session's logic) and **Pack logic**.
- Pack logic never shows the session's logic: without a running PopTracker it shows the last known checks, muted.
- The pack's item grid shows with the Mixed and Pack logic views only, or where the pack has no map.
- The generated map is a tree of parent panels, narrower and calmer.

### 0.24.11: The pack's item grid
No schema change. Gateway and tracker belong together. Each tracker pack is prepared again by itself at the gateway's
first start.
- A slot's panel shows its tracker pack's item grid with the map, each item as PopTracker has it right now; compact
  or all grids. With the game server asleep, and in a finished session, it shows the last known state.
- An Administrator's pack list says how many items each layout has, and what wasn't taken.

### 0.24.10: The game's map fits its frame; a locked slot has no available checks
No schema change.

Changed:
- The game's map shows whole in its frame; wheel and pinch zoom, a drag moves, a double click shows it whole. An
  auto-fit toggle is remembered in the browser.
- The maps' buttons are tabs joined to the frame.

Fixed:
- A slot still locked has no available checks again, and its map doesn't show the pack's own logic.

### 0.24.9: The available checks from the pack's logic
No schema change. Tracker and gateway belong together.
- A slot whose game has a tracker pack in use gets its available checks from the pack's own logic while the game
  server is awake: on the dashboard, in its panel and on the map. Checks the pack doesn't judge, and whether the goal
  is in reach, stay with Randogeddon's logic.
- A small folded map marks such a count: green while PopTracker reports, grey with the last known count.
- At most eight PopTrackers run at once by default (`POPTRACKERS_AT_ONCE`, four before), each 140 to 190 MB: plan the
  gateway's memory limit with them.

### 0.24.8: The pack's own logic on the map
No schema change. Tracker and gateway belong together.

Added:
- The game's map shows the pack's own logic, run by PopTracker in the gateway while the game server runs: green
  reachable, yellow sequence break, blue visible only, red not reachable. It never wakes a game server.
- *Pack's logic | Our logic* chooses whose logic colours the map.
- *Follow*: the map shown follows the one the pack switches to.
- A dropdown for the pack's maps where their buttons don't fit.
- The tracker packs' reader understands more ID tables, unnamed locations and layouts' tabs.

Changed:
- At most four PopTrackers run at once by default (`POPTRACKERS_AT_ONCE`); it, `POPTRACKER_IDLE_MINUTES` and
  `POPTRACKER_FPS` can be set in the compose file's environment.

Security:
- PopTracker never gets the slot's password, and a pack's Lua can't act on the game: only what a tracker asks for is
  passed on.

### 0.24.7: Game icons that can be uploaded; PopTracker in the gateway's image
No schema change. Tracker and gateway belong together.

Added:
- PopTracker 0.36.0 (GPL-3.0-only, unchanged, with its source) in the gateway's image, not used by any view yet.
  `POPTRACKERS_AT_ONCE` (8), `POPTRACKER_IDLE_MINUTES` (10), `POPTRACKER_FPS` (4); `POPTRACKER` empty turns it off.

Fixed:
- Game icons can be listed, uploaded and removed on a built server (0.24.6 answered HTTP 500), and the section says
  what is wrong.
- The gateway makes `data/gameicons/` where it is missing.
- A tracker pack's ID table named `Locations.MAPPING` is read too.

### 0.24.6: Game icons; tracker packs with .jsonc files
No schema change.

Added:
- Game icons: Administrators upload a picture per game (PNG, JPEG, GIF or WebP, at most 4 MB, 16 to 2048 pixels each
  way), shown in place of the game's initials. They are kept in `data/gameicons/`.

Changed:
- Packs prepared by an older gateway are prepared again by themselves.

Fixed:
- Tracker packs with `.jsonc` files show their maps.
- Places whose numbers are written as strings, or whose map's name differs in case, are no longer left out.
- A pack's notes name the files and sections that weren't found.

### 0.24.5: The games' maps from PopTracker packs
No schema change.
- Administrators upload PopTracker packs (a zip of up to 64 MB) and tie each to a game; a pack is in use once it is
  switched on, one a game. They are kept in `data/trackerpacks/`.
- A pack is only read as data; its rules and Lua are never run.
- A slot's *Map* tab shows its game's own maps where a pack is in use, with a switch *Generated | Game map* (not on
  share links). Squares are coloured by Randogeddon's logic, split where they stand for several checks.
- The game's map zooms and has the filters, sizes and legend of the generated one. Hovering or tapping a place lists
  its checks; checks without a place are listed below the map.

### 0.24.4: The finishable pill
No schema change.
- A slot whose goal can be reached with the items it has now gets a pill, the goal's flag drawn hollow; a person's
  card counts them. Not for a slot that is done or locked, or where the logic doesn't fit the seed.

### 0.24.3: The map's lock panels
No schema change.
- On the map, a lock is a panel of its own between a box and what it opens, naming only the items.
- The map is less spread out: at most a dozen boxes for a big region, and no empty room between branches.
- A name shown on hover at the map's lower edge is no longer cut off.

### 0.24.2: The map's locks
No schema change.
- The list above the map of what opens each blocked region is gone; the region's box names the items on hover.
- Where such an item is, is no longer sent for the map, hinted or not.

### 0.24.1: Lockageddon
No schema change. The first build since 0.23.11. Sessions made with World Locks keep running as they are; new ones
with locks use Lockageddon.

Security:
- Nobody connects as the lock slot, even with its password: a client there could release its items and keys.
- The lock slot can't be given to a player, opened to all or hosted, and its password is in no list players get.

Added:
- Lockageddon, the locks' own APWorld, in place of World Locks: no other game gives up a filler for a key any more.
- A found key (or *Unlock*) also hands out the item in the key's location to its player.
- Several keys to a slot (1 to 16), any one of which opens it, and SyncLocks: slots that open together with one key.
- Keys are named with a game's own word where it has one (*Boat* for The Wind Waker).
- The map draws every connection as a line and lists what opens each blocked region.

Changed:
- The new session's form: a checkbox *Use locks*, how many slots start open at least, the locks' progression
  balancing and accessibility; it fits a phone.
- Uploaded seeds with a Lockageddon slot, YAMLs that could roll one and slots named `Lockageddon` are refused.
- Building: dependencies come from the package registry's public Maven repository unless a mirror is set.

Fixed:
- The new session's form goes on to the session it made.

## Phase 23: Full Code Review & Security Check
The whole code reviewed and its security checked, a version for each part, and what was asked for on the way.
Migrations run by themselves; see each version's notes for what else it needs (0.23.10: an entry point on 38281).

### 0.23.11: What a browser run of the demo found
No schema change. The last build of Phase 23.

Changed:
- The base images of Debian, Go and Python are raised to their current builds.

Fixed:
- A slot opens about a second after its key is found (up to about 15 s before).
- Cheats, *Hint an item*: the list holds only the slot's real items.
- A game server whose save can't be read says so instead of "gave up (crashed again and again)".
- The admin panel's head line and session picker show the game server's state at once.
- The demo's simulated players try a slot again that is refused as locked.

### 0.23.10: Web pages that connect as a client
No schema change. Needs an entry point on 38281 in Traefik and the port open (`.docs/OPERATIONS.md`); without them
nothing changes.

Added:
- Trackers and clients that are web pages reach a session at `<session-id>.randogeddon.eratiem.net` without a port:
  the game servers also answer on 38281 (`TRAEFIK_AP_ENTRYPOINTS`).
- Cheats, *Hint an item*: *Only the slot* (the default) hints the slot without the location, or *Slot and location*.

Fixed:
- Randogeddon Bridge offers a session to its support or a watcher who also plays a slot in it.
- A new password also ends a login that still waits for its two-factor code.
- The forgotten-password page names the right limit.

### 0.23.9: A forgotten password
Schema 30 (a table for the reset links).
- **Forgot your password?** on the login page, where a mail server is set: a link by mail, valid 15 minutes and once,
  at most 3 an hour. Every login of the account ends; two-factor login stays. It never tells whether an account exists.
- Obvious new passwords are refused (name or address, patterns, runs, common words). Existing ones stay.
- Every password field has an eye that shows what was typed.
- An invitation, login or reset link opened in the tab of the login page is followed.

### 0.23.8: What the review left

Added:
- Confirmations take Enter and Escape; a tip opens when its button gets the focus by keyboard.
- Polling pauses while the page's tab is hidden.

Changed:
- A slot's name is refused only where Archipelago would change it or fail on it: any brace, and `%` only as `%%`,
  `%player%` or `%number%`. With locks, "Locks" is refused too.
- The reason of a slot's logic warning is only for Session-Managers, Support and Administrators.
- At most twelve database connections for the tracker, six for the gateway; no temporary tables for either.
- A login cookie from before 0.23.5 has its login ended.

Fixed:
- The gateway no longer writes a stop for session folders whose session is gone.
- The deploy's switch changes nothing when the minecraft folder can't be moved.

### 0.23.7: The scripts, the containers and the dependencies reviewed
To know before updating:
- With the proxy or Traefik overlay, `.env` needs `TRUSTED_PROXIES` (Traefik's address) and `BASE_DOMAIN` (no default
  any more): compose refuses every command without them, the nightly dump too.
- The database's container is made anew (postgres 18.7, memory limit 1 GB: `POSTGRES_MEMORY`).
- The minecraft service's folder is `minecraft/` beside `data/`; the switch moves it once.
- The local overlay and the demo publish on 127.0.0.1 only; an override that publishes elsewhere has to say so.

Security:
- Without `TRUSTED_PROXIES` every peer's `X-Forwarded-For` was believed. `PUBLISH_ADDRESS` binds the ports to one
  address.
- Everything a build takes is pinned by content; `scripts/base-images.sh` says when an image has a newer digest.
- A release's tag must be signed by a key in `release-signers`, and its dependencies pass an audit
  (`osv-scanner.toml` holds what is accepted).
- The gateway's user could have swapped the minecraft folder in `data/` for a link to any folder of the host.
- The database has limits and fewer capabilities; the tracker's file system is read-only; gateway and minecraft
  service have health checks.
- The deploy passes its values as arguments, one deploy at a time; the server's `.env` is kept at mode 600.

Changed:
- The image build runs the shared, database and wrappers' tests too.
- The deploy says how old the newest nightly dump is, and warns above 36 hours.

Fixed:
- A rollback uses the version's own compose files and goes to the last version that passed the check.
- The switch pulls, stops and dumps before it writes its settings, refuses a stopped database, and checks the gateway
  and the minecraft service too.

### 0.23.6: Archipelago's wrappers and World Locks reviewed
Nothing has to be set, but a compose override that sets `user:` for the minecraft service must go.

Security:
- The gateway follows no symbolic link in shared folders: a world's code could have read its tokens.
- Archipelago's processes can't replace its code and have limits; hosted Minecraft servers run as their own user.
- A YAML that could become a World Locks slot is refused: a player could have locked others' worlds.
- Passwords are masked in Archipelago's and Minecraft's logs; a chat line no longer counts as a join or leave.
- `!getitem` is off for everyone: items by cheat come only through the panel, logged.

Added:
- A slot whose rebuilt logic doesn't fit the seed keeps its numbers and map, with a warning.
- The form refuses slot names Archipelago would change (over 16 characters; `%`, `{`, `}`) and says how many filler
  items the keys take.

Fixed:
- A world that started locked shows its real available checks and map once opened.
- World Locks removes exactly the filler it chose (a generation could end as "unbeatable").
- The available checks are closer to the seed.
- A save that can't be read stops the game server instead of starting a new game over it; the last readable save is
  copied at each start.
- A spoiler log's fallback playthrough no longer has holes; a generation whose place was freed is ended.

### 0.23.5: The web app reviewed
Everyone is logged out once: the login cookie has a new name over HTTPS (`__Host-randogeddon_session`).

Security:
- The tracker refuses changes asked for by another site's page, and no sibling address can set the login cookie.
- A running session's spoiler log also asks before it shows when opened by its link or in the support's panel.
- Control and direction-changing characters are taken out of what players write (chat 500 characters, an alias 32),
  so it can't pass for another's line; slot names with them, `.` or `..` are refused.
- A stricter page policy; the service worker keeps only the app's own files.
- A logout that didn't reach the server says so; login and invitation links leave the address bar and the history.

Added:
- Every control works by keyboard, with a clearly visible focus ring.
- File pickers remember a folder for each kind of file and say when a file is too large or can't be read.
- The spoiler page opens on *Everything*; a person's panel opens on the share-link page too.
- *All sessions* shows the list; someone with exactly one session is always in it.

Changed:
- Lighter: the map's hover, the slot panel and the sections redraw and ask less, also while the tracker is away.

Fixed:
- An open dashboard or share-link page goes on by itself after a tracker restart or a new login.
- "Complete" and 100 % show only when every check is done.
- A generation lost to a tracker restart ends the form's waiting; dropped failures are shown; buttons can't be
  pressed twice.
- The map's hover shows a check's current state.

### 0.23.4: The database reviewed
Schema 29. The update recreates the database's container; nothing has to be set.

To know before updating:
- Recovery codes of accounts that turned two-factor login on before 2026-11-17 are deleted: make new ones under *Your
  account*. The authenticator works as before.
- A server whose programs used the database's superuser gets roles of their own by itself.

Security:
- Each program has its own database role, never the superuser's, with passwords derived from `POSTGRES_PASSWORD` and
  `INTERNAL_TOKEN` where none are set; the gateway's role is limited.
- The database has its own network, and its superuser logs in only inside its container.
- Statements end after 20 s, waits for a lock after 5 s; addresses and password hashes no longer reach the log.
- Used login links are deleted; a deleted account loses its name and preferences.

Added:
- An account has a time zone (the browser's); mails give their times in it, else in UTC.

Fixed:
- A dump is whole or not there, and a restore stops at the first error.
- A seed already used by a session set up in the panel is refused for a second one.
- Deleting a session removes its events and snapshots too (they showed in the next session of that ID).
- Events are no longer passed over, and a live snapshot can't overwrite a finished session's archive.
- A restart replays only the events since the last kept state.

### 0.23.3: Randogeddon Bridge reviewed
A bridge from before still works; the fixes on the player's PC come with the new download.

Security:
- Closing a relay, logging out or an ended key ends the games connected through it.
- The key goes only to the dashboard it was made for, and unencrypted only to `localhost`; no redirect is followed.
- The bridge page's token is no cookie any more: its link works once, for five minutes.
- The signing key's fingerprint is shown under *Your connection* and in the README, to check a download against.
- At most 32 games a relay or tunnel; the limit of ten keys an account also holds for simultaneous requests.

Fixed:
- Only the dashboard's own "key gone" answer logs the bridge out; an outage did too.
- A refused tunnel says why and fetches a renewed key; the server's reason for closing reaches the game.
- Sessions where the user has only open-to-all or hosted slots are offered; sessions show their titles.
- The bridge stays open while a game is connected, also with its page closed, and quits when the last game left.

### 0.23.2.9: What the reviews left
- The map's tree follows the open ways first: no open box stands behind a blocked one while an open way leads to it.
- *Copied* shows only when the browser took the copy.
- A Minecraft Dig patch is read up to 4 MiB; a broken one is no slot and no longer costs the session its others.
- A finished session's Minecraft server stops within about 33 s.

### 0.23.2.8: The spoiler log as views
- *Everything* is now *Settings* (the seed's and each slot's options) and *Placements* (where every item lies).
- *Paths* lists each location of the playthrough with the regions to it; both can be narrowed to a slot and searched.
- The log as text has its own tab, *Text*.

### 0.23.2.7: The pinned live feed floats on the dashboard too
- The pinned live feed is a movable window on the dashboard as well; the browser remembers where it was moved.

### 0.23.2.6: The map says what is blocked, and is tighter
- Regions the slot's logic can't reach yet are marked: a lock, a dashed edge, dimmed. After an update a session's
  logic says so once it was built again.
- The *received* and *sent* pills count every item, not only progression.
- The map is tighter.

### 0.23.2.5: Lighter builds
- native-image builds with a heap of 6 GB at most (`NATIVE_MAX_HEAP`); the demo's images build quickly.
- `DEMO_IMAGES=<version> ./scripts/demo.sh` runs the demo on published images, building only the web app.

### 0.23.2.4: The spoiler log and the cheats from the seed on
- The spoiler page, the hints and the cheats are there as soon as the session is, without waiting for the playthrough.
- The spoiler page has tabs: *Everything*, *Playthrough* and *Paths*, the last two once the log has them.
- A hint's *Next in playthrough* is offered only once there is a playthrough.

### 0.23.2.3: The live feed pinned, and every copy says that it copied
- The live feed can be pinned: it stays on every view, as a movable, foldable window where a view has no place for it.
- Every copy button shows that it copied.

### 0.23.2.2: The map over the window, and in full screen
- The map can be enlarged over the whole window, then to full screen, and back a step at a time.

### 0.23.2.1: The gateway's decisions
Security:
- Archipelago's Python runs as a user of its own (uid 1100; the gateway stays 1000): APWorld code could read the
  gateway's secrets. The container starts as root with only `SETUID`, `SETGID` and `KILL`. All sessions share that user.
- The minecraft service has its own `MINECRAFT_TOKEN` and mounts only `data/minecraft/`; without it hosted Minecraft
  is off.
- Each game server has a room password only the gateway and the tracker know: no connecting past the gateway.
- Only a `Connect` with a slot's right password wakes a sleeping game server.
- At most 32 connections that haven't joined yet per address; `TRUSTED_PROXIES` is the gateway's setting too now.
- The gateway's database role adds only its own kinds of events (migration V28, no data changed).

Changed:
- `!admin` is gone and `AP_ADMIN_PASSWORD` ignored; remote commands go through the panel's console, which refuses
  lines that set a password.
- Out of memory, a generation or logic build ends first, then a game server, the gateway last.

**Updating:** nothing by hand: the deploy copies the new `docker-compose.yml` (needed for its `cap_add`) and sets
`MINECRAFT_TOKEN`. **Rolling back** to 0.23.2 or earlier: first `chown -R 1000:1000 data/` on the server; hosted
Minecraft stays off.

### 0.23.2: The gateway reviewed
Security:
- Before it joins, a client may send only `Connect` and `GetDataPackage`, 32 packets in all: without a password it
  could run the gateway out of memory.
- Process output is cut at 2,000 characters a line, chat and link events at 1,000: a player could fill memory, log and
  database.
- The slot's password is compared in constant time; taking someone off a slot also closes a connection being made.
- Seeds and APWorlds are read with limits (spoiler log 64 MB, APWorld 1 GB unpacked).

Fixed:
- Ending a logic build frees its place and the APWorld library at once (blocked for up to 30 minutes).
- Deleting a session deletes only its own Minecraft servers and worlds, not those of an ID that starts the same.
- A game server that can't be started fails after five tries; a killed one ends like any other.
- One session generates once at a time; a waiting generation can be cancelled at once.
- Players no longer stay *connected* after a killed gateway; a broken-off seed upload is refused with a reason.

### 0.23.1.1: The map's lines, scrolled sideways, the share links' streams as a setting
- The map is a tree from its start, its lines in the gaps; hovering a box marks and names what else it connects to.
- The map scrolls both ways, by bars or by dragging.
- *Share-link streams per address* is a setting under *Users* (default 20, empty: no limit).
- The dashboard shows Administrator parts only to a login that may act as one.

### 0.23.1: The tracker reviewed
Security:
- Administrators act as such only through single sign-on, unless `ADMIN_PASSWORD_LOGIN=true`. **Updating:** a server
  without single sign-on has no Administrators until it is set.
- `TRUSTED_PROXIES`: the forwarded client address is believed only from these peers (unset: from every peer).
- Granting the Administrator flag or resetting or turning on its two-factor ends the account's other logins.
- Seed uploads are refused unread unless from an Administrator: any login could fill the tracker's memory.
- The mail limit counts by account and includes refused tries: addresses could be probed for accounts.
- Who is left without a slot in a session, or is suspended or deleted, loses its slots' passwords and connections.
- Wrong two-factor codes and passwords count per account (429 after 10 in 10 minutes); new-session routes are paced;
  a share link's streams are limited to 20 per address.
- Gateway error texts go only to a session's managers and Administrators; the log names no e-mail addresses.
- Control characters in console lines and unsafe characters in e-mail addresses are refused.
- Support can no longer restart a spoiler-log run; the single sign-on provider must name the configured issuer.

Fixed:
- An unreadable session event no longer stops that session's tracker; a failed database read locks nobody out.
- Unknown sessions and accounts answer 404, not 500; a session can't lose its last Session-Manager.
- A failed sign-up keeps its invitation, and an invitation whose mail failed can be sent again.

Changed: the top panel's pills say what they are (*Game server: live*, *Logic: running*).

## Phase 22: Maps
A map in every slot's panel, generated from the logic, and the panel in tabs. No migration; the maps need the gateway
and the tracker of 0.22.4.

### 0.22.4.1: The map whatever a region is called
- Games with unusual or repeated region names no longer lose their map and the session's available checks.
- One slot whose logic fails no longer fails the others'; the logic's log says it.
- `scripts/deploy.sh --switch` switches the server to a commit's already published images, building nothing.

### 0.22.4: The map
- A slot's panel has a *Map* tab for every game: regions as boxes, locations as dots (checked, open, available now),
  with filters. Checked locations say what they held; nothing is spoiled before.
- Regions with many locations are split into groups by the locations' names.
- Not for seeds from elsewhere, races and sessions from before 0.19.3.

### 0.22.3: The slot panel in tabs, locked slots as not started
- A slot's panel has tabs: *Checks*, *Transported items* and *Connections*, each with a filter.
- The Overview counts a locked slot as not started.

### 0.22.2: A session's control on a phone, the ID as typed, one-line fields
- *State and Control* wraps on a narrow screen instead of being cut off.
- The session ID's field turns spaces into `-` as typed and drops anything before the first letter and a last hyphen.
- *Your connection* keeps its fields on one line, cut in the middle, the whole on hover.
- The bridge's page copies an address as shown, its host, its port or as `ws://`.

### 0.22.1: Icons for the connection, the session ID as typed
- *Your connection* has icons for copy, show and hide.
- The session ID's field takes only what a subdomain allows, at most 40 characters.
- Creating a session: *Plando* (was *YAMLs may plan*) and *Generation* are apart.
- The panel goes to a new session's page once it is generated.

## Phase 21: Floating Panels – Slot & Player
Lighter slot and player panels, a session's slots editable while it runs, logs in tabs, the page as wide as the window.
Updating: migration V27; the deploy builds a third image (`minecraft`) and sets `MINECRAFT_IMAGE`.

### 0.21.8: Lighter panels, the connection's fields
- The slot's and player's panels show their lists a page at a time; big slots made the browser lag.
- Remaining locations have a filter and list the ones reachable now first.
- *Your connection*: buttons inside the fields; the server is copied as shown, its host, its port or as `wss://`.

### 0.21.7: Editing a slot
- The panel's slots are edited one at a time, and *Hosted* can be switched while the session runs; a slot gets a new
  password when someone who held it no longer does.
- A hosted Minecraft server stops when its session is finished or paused; its idle time survives a gateway restart.
- *Unlock* now checks the location that holds the key; the other lock cheat is a free hint for it
  (*Hint its key's location*).

### 0.21.6: The players' panels fill the space
- The players' cards fill as many columns as fit, without gaps.
- The hosted Minecraft servers have an image of their own, `minecraft`; the deploy sets `MINECRAFT_IMAGE`. Rolling back
  to before 0.21.6: tag 0.21.6's `minecraft` image for that version first (`.docs/OPERATIONS.md`).

### 0.21.5: The whole window
- The page grows with the window instead of stopping at 1,400 dp.

### 0.21.4: New icons
- New icons for *sent*, *released* and the available checks.

### 0.21.3: A running session's slots, a shorter README
- *Slots* in the Management panel changes who plays each slot while the session runs, also inviting by e-mail.
- Whoever loses a slot loses its connection: the slot gets a new password, except a hosted one running elsewhere.
- The README is shorter; the details are in `.docs/`.

### 0.21.2: Slots open to all, hosted slots for certain players
- Every slot can be *Open to all*: every player of the session plays it; the dashboard shows it under *Everyone*.
- A hosted slot can go to certain players only.
- Database: V27 (`session_open_slots`); slots hosted so far are open to all.

### 0.21.1: The logs in tabs
- The Management panel shows all of a session's logs as tabs, each only to who may read it.

## Phase 20: Hosted Minecraft Dig
Minecraft Dig servers hosted by Randogeddon, reached through Randogeddon Bridge. Updating: migration V26; hosting needs
`MINECRAFT_EULA=true` and bridge 0.20.5 or newer. Not yet tried with a real Minecraft client.

### 0.20.6: Phase 20 done
- Phase 20 done; only planning (*Maps*, Phase 22).

### 0.20.1: Found out first
- Only findings and decisions: 3 GB per server, started when a player joins through the bridge, asleep like the game
  servers, a fresh world for each seed.

### 0.20.5: Hosted here only when an Administrator says so
- A Minecraft Dig slot's server runs here only when an Administrator switches it on (*Host here*); Session-Managers can
  switch it off, its world stays.
- The tunnel uses a key made from the slot's password: players reach the server but can't connect as the slot.
- Database: V26 (`session_hosted_slots.direct`); slots hosted so far aren't hosted here.
- Updating: the tunnel needs bridge 0.20.5 or newer.

### 0.20.4: The Minecraft servers in the panel
- A *Minecraft* section shows each slot's server with *Start* and *Stop*, its log for Administrators.
- `MINECRAFT_EULA=true` in `.env` accepts Mojang's EULA (default false: nothing runs); the setting `minecraft_eula` is
  gone.

### 0.20.3: The tunnel
- The bridge opens a tunnel for a Minecraft Dig slot: `localhost:<port>` for Minecraft 1.19.4's *Direct Connection*.
- Looking at the server list wakes nothing; a join starts the server and waits for it, 4 minutes at most.
- Fixed: a deleted session's Minecraft server kept its relay open for the next one.
- Updating: the tunnel needs bridge 0.20.3 or newer.

### 0.20.2: The Minecraft servers
- New service `minecraft` for the hosted servers (Forge 1.19.4, up to 3 GB each); limits `MINECRAFT_MEMORY` (3.5 GB)
  and `MINECRAFT_SERVERS` (1 at once). Worlds are kept in `data/minecraft/`, made anew for a new seed.
- A server connects to Archipelago once a player is on it and sleeps like the game servers.
- Nothing runs until an Administrator accepts Mojang's EULA.

## Phase 19: Generating, Keeping, Showing
Generating like the Launcher, a session's state kept in the database, clearer slot states and panels. Updating:
migrations V24 and V25; `tracker.json` and `archive.json` are imported once.

### 0.19.20: Phase 19 done
- Phase 19 done; only planning (Phase 21).

### 0.19.19: Cheatable locks
- Two cheats for a locked slot: *Check its key's location* and *Unlock* (gives the key, checks nothing); both are in the
  live feed.

### 0.19.18: Icons on the players' pills; deaths and traps per slot
- The players' pills are an icon and a number, the word as tooltip.
- Deaths and traps each slot sent (DeathLink, TrapLink) are counted per slot and person.

### 0.19.17: Available checks
- Each slot shows how many checks its logic reaches now; the last known count in grey while the logic doesn't run.
- The session's logic runs as a process of its own beside the game server; the panel's *Logic* section has its state,
  *Build again* and, for Administrators, its log.
- Not for seeds from elsewhere, races, sessions from before 0.19.3, or after one of the seed's APWorlds changed.

### 0.19.16: Icons in the Overview's pills
- The Overview's pills are an icon and a number, the word as tooltip.
- The Session tile shows whether the game server runs and its uptime.
- Section titles are no longer squeezed on a phone.

### 0.19.15: No totals for the players; icons in the Overview
- Received and sent progression items show no totals any more: they told how much is still missing.
- The Overview's tiles have icons and pills; a person's slots and done are one pill.

### 0.19.14: Nothing cut off
- Fixed: person cards and slot rows were cut off at their end.
- The two bars have icons instead of labels.

### 0.19.13: Progression checks, received and sent
- The second bar is the progression checks in the slot's own world.
- Received and sent progression items are pills; the person header too.

### 0.19.12: Checks and progression, apart
- Two bars instead of one for slots and persons: *Checks* and *Progression*.

### 0.19.11: The dashboard's states and tiles
- A slot's state in a new order: released, complete, goal, locked, online, idle, not started, with the time beside it.
- *Online* replaces *playing*: a game client is connected now.
- States survive a restart; releases from before 0.19.9 may be unknown.
- New Overview tiles: *Finished*, *Items* and *Links*; *Online* is part of *Slots*.

### 0.19.10: A session's state in the database
- The dashboard is no longer empty while a game server sleeps: its last state is kept (`session_snapshots`, V25).
- The feed, connection logs and times are replayed from the database's events, no history file any more; finished
  sessions' archives are there too. The old files are imported once and left in place.
- The tracker's state volume holds only the TOTP key file, if `TOTP_KEY` isn't set.

### 0.19.9: Nothing is lost while the tracker isn't connected
- The gateway writes every game server's events into the database (`session_events`, V24) and the tracker reads them
  there: nothing is missed over a tracker restart, and it knows who is connected.
- Whoever wakes a sleeping session is shown as online.

### 0.19.8: A session from a seed generated elsewhere
- Administrators can make a session from a seed's `AP_<seed>.zip` (up to 64 MB) with *Use a generated seed…*.
- The zip is checked before use; its files for the players are not: they come from whoever generated it.
- Such a session has no locks, no later spoiler levels, and only one session per seed.
- An upload waits an hour for its session, at most eight at once.

### 0.19.7: A playthrough that doesn't give up
- When Archipelago can't reduce a playthrough, the unreduced one is shown and marked, instead of none.
- A stopped spoiler run can be started again with *Try again*.
- The bridge's files carry their version: `randogeddon-bridge-<version>-<os>-<arch>`.

### 0.19.6: The room asks for the password
- Fixed: clients that send a password only when asked for one (Brotato) were refused.
- The live feed shows DeathLinks and TrapLinks (filter *Links*) and has pages and a search.
- `scripts/deploy.sh --publish` publishes a version without touching the server.

### 0.19.5: The generation's settings per session
- New options for a session: *YAMLs may plan* (plando), *No progression balancing* and *Race mode* (no spoiler log).
- A slot with several game clients says how many; a leaving text client no longer counts as the game leaving.
- Slots keep their order; *Sort* orders each person's slots too.

### 0.19.4: Generations at once
- Several generations run at once: the cores less one, or `GENERATIONS_AT_ONCE`; each needs its own memory.
- A level-3 spoiler run is paused for a new session.
- An APWorld upload or removal waits for running seeds and level-2 runs; level-3 runs start over after it.
- *Spoiler log* and *Cheats* show only once the session has its playthrough.

### 0.19.3: The spoiler log in stages
- A session starts right after its seed; the playthrough and the paths are worked out in the background and survive a
  gateway restart. An APWorld changed since stops it.
- The spoiler log, the hints and the cheats wait for the playthrough.
- The dashboard shows that the log is being completed; the panel's *Spoiler log* section has its level, state and log.

### 0.19.2: It isn't stuck
- Under the generation's bar: how long it runs, and whether it is working, waiting for its turn or not responding.

### 0.19.1: Back to the generation's bar
- After *Generate and start* the page goes back up to the generation's bar.

## Phase 18: Code Optimization
Faster pages, a smaller gateway image, game servers that sleep, generation in the background.
Updating: nothing to do; `AP_PORTS` is gone, `GENERATION_MINUTES` is new and optional.

### 0.18.18: The Archipelago section
- The panel's *APWorlds* is now *Archipelago*: supported versions, and bundled and custom games in one list.

### 0.18.17: Phase 18 done
- Phase 18 done; nothing else changed.

### 0.18.16: An APWorld's version in the library
- The library shows each APWorld's game and version; its tip has the file, its size and the oldest Archipelago it needs.

### 0.18.15: Tips to copy, invited players' addresses kept to Administrators
- Security: only Administrators see invited players' e-mail addresses; dashboard and panel showed the part before the
  `@` to everyone, and Session-Managers the whole address. Older sessions keep the old name until the sign-up.
- A tip's text can be selected and copied; long messages have a *Copy* button.

### 0.18.14: The audit's leftovers
- The Management panel's account and person panels fit the window's height and scroll inside.
- Otherwise shared components and build settings only.

### 0.18.13: How the sessions' game servers work, explained
- The README explains how a session is created and a game server's life.

### 0.18.12: Generation in the background, with its log; tips that stay
- A new session generates in the background: the page can be closed or reloaded, and *Cancel* ends it.
- The generation's log is shown with a search; a failed one is kept an hour and can be downloaded.
- The game server's log keeps 10,000 lines, in pages and searchable.
- Tips stay while the pointer is on them.
- API: `POST /api/sessions` answers 202; the progress is at `GET /api/sessions/new/creation`.

### 0.18.11: The web app's shared helpers, and the browser's own menu
- A right click shows the browser's own menu.
- The web app's requests, page frame and repeated components are shared.

### 0.18.10: Game servers that sleep
- A game server without players sleeps after *Sleep after (minutes)* (under *Users*; default 30, 0: never) and starts
  when a player connects. Hosted slots don't count as players.
- The gateway starts no game server at its own start.
- *Keep running without players* is an Administrator's switch per session (`sessions.keep_running`, V23).

### 0.18.9: Game servers without a port pool, and no crash loop
- `AP_PORTS` is gone: a game server takes any free port inside the container.
- *Game servers at once* is a setting under *Users* (default 8, empty: no limit; a few hundred MB each).
- A game server that crashes 5 times in a row, each within a minute of its start, stays down until *Start*.
- A generation may take 60 minutes (was 10), set with `GENERATION_MINUTES`.

### 0.18.8: The web app in packages by area
- The web app's code is split into six packages; nothing changes for users.

### 0.18.7: The server's big files by part
- The server's big files are split; nothing changes for users.

### 0.18.6: The stores in files by area
- The database stores' code is split by area; nothing else changed.

### 0.18.5: `shared` in files by area
- The shared module's code is split by area; nothing else changed.

### 0.18.4: A slimmer gateway image, a build that redoes less
- The gateway image is 725 MB instead of 1.2 GB; builds reuse unchanged results.
- Fixed: a new session's tracker connection could fail at first and come back only 10 s later.

### 0.18.3: One look per session, not per viewer
- All viewers of a session share one look at it: with 60 viewers 0.8 % CPU instead of 5.7 %.
- The panel's overview answers faster.

### 0.18.2: The web app compressed once
- The web app's files are compressed when the image is built: 3.4 MB to load instead of 4.5 MB, over HTTPS.

### 0.18.1: The baseline and the audit
- `scripts/measure.sh` measures a local stack; the results are in `.docs/MEASUREMENTS.md`.

## Phase 17: A Repository That Can Be Shown
The servers' details left the repository and its history; the GitHub repository was made anew (pull requests from #1).
Updating: clone again. Maven mirror and registries are each machine's settings (`randogeddon.maven`, `deploy.env`).

### 0.17.2: Phase 17 done
- The history cleaned and signed again, tags and dates kept; the GitHub repository and its pre-releases made anew.

### 0.17.1: The servers' details out of the tree
- `infra/`, `.docs/INFRA.md`, `.docs/MAIL_MIGRATION.md` and the scans' findings moved to a repository of their own; the
  backup units to `scripts/`. Addresses, IDs and domains in the text are placeholders.
- The Maven mirror is a setting: `randogeddon.maven` or `RANDOGEDDON_MAVEN` (its login's name: `randogeddon.maven.name`,
  `RANDOGEDDON_MAVEN_NAME`, default `mirror`); without one, the public repositories.
- `scripts/deploy.sh` takes `IMAGES` (no default any more), `RANDOGEDDON_MAVEN` and `BRIDGE_REGISTRY` from the
  environment or `~/.config/randogeddon/deploy.env`; the bridge goes to Artifact Keeper only with `BRIDGE_REGISTRY`.
- The mails' sender is `MAIL_FROM`, else `MAIL_USER`; no fixed default.

## Phase 16: English and German Side by Side
Every page looked through in both languages, and what came up with it.
Updating: migration V22 runs by itself.

### 0.16.15: Phase 16 done
- Only the to-do list; still open: Compose Multiplatform 1.13.0 once it is stable.

### 0.16.14: Ctrl and the mouse wheel zoom, and which copy a hint names
- Ctrl and the mouse wheel (or a trackpad's pinch) zoom the page again.
- An item hint names a *Random copy* or the *Next in playthrough* (with the spoiler log's placements known).
- Font mode: *Theme's default* is now *Font's default*.

### 0.16.13: Zoom without a reload
- A browser zoom or a screen with other scaling no longer reloads the page, which lost forms, uploads and progress.
- Compose Multiplatform 1.13.0-beta02 (was 1.12.2).

### 0.16.12: The ID that is generated, and an upload without its line
- Fixed: a new session showed another ID while it generated.

### 0.16.11: An upload's errors in its pill
- Why an APWorld was refused is in its pill's tip only.

### 0.16.10: APWorld uploads as pills
- Each uploaded APWorld is a pill that fills like a bar and shows its state by colour; its tip says which games it
  brought or why not.

### 0.16.9: Newer lists for the word filter
- Unwanted words come from three lists (LDNOOBW, BadWords, Google Profanity Words): about 9,600 words of 17 languages,
  without the ordinary ones. `scripts/unwanted_words.py` keeps its downloads in `output/unwanted-words/`.

### 0.16.8: A hint names one place
- An item hint names one random copy that is neither checked nor hinted, not all of them; without the spoiler log's
  placements it still uses `/hint`. Once every copy is checked or hinted, it is refused.
- A location that is hinted already is refused and not offered.

### 0.16.7: More to see while a session is made, less for a locked slot
- A locked slot's patch files are neither shown nor handed out to its players until its key is found.
- A new session's progress shows four steps (*Check*, *Generate*, *Set up*, *Start*) and waiting for another session.

### 0.16.6: A new session, out of the way while it generates
- While a session generates, only its progress shows; a failure brings the form back.
- A session ID is checked as it is typed.

### 0.16.5: The Management panel, and names with rules
- User names: only letters without accents, digits and `_`; names like *Admin* or *Support* are reserved. Existing ones
  stay; names from Authentik are made to fit.
- Unwanted words are refused in user names and session IDs (about 1,400 words of 15 languages, LDNOOBW).
- The panel is the *Management panel*; support helps only there, and can add watchers and make the share link.

### 0.16.4: Support in the panel, and a spoiler log that stays usable
- Support finds its sessions in the panel, each with its dashboard and the *Support* section.
- The full spoiler log comes 300 lines at a time (`GET …/spoiler/log`) and is searched on the server
  (`GET …/spoiler/search`, one search per user every half second, else 429).
- Fixed: a new session's playthrough showed steps as checked that weren't.

### 0.16.3: The pages, after a look through them
- *Your account*: language, mode and font mode as buttons. *Users*: more time-outs, from 1 hour to 30 days.
- A linked account takes the address Authentik has, verified or not, and its window says if it isn't (V22,
  `users.email_verified_by_provider`); finding an unlinked account by its address still needs a verified one.

### 0.16.2: A clean first start
- On a new database the gateway waits up to 2 minutes for its login and tables instead of failing and restarting.

### 0.16.1: The texts, read side by side
- About 150 texts reworded in both languages.

## Phase 15: More Polish
Accounts can be timed out, suspended or deleted, and running sessions are limited per user, counted by who created them.
Updating: migrations V20 and V21 run by themselves; the limit so far stays as the default.

### 0.15.2: Sessions per user, per user; Phase 15 done
- An account can have its own limit of running sessions (*Users*); the default moved there, *Settings* is gone.
- The limit counts the sessions someone created, not those they manage. Migration V21 (`users.session_limit`,
  `sessions.created_by`, filled from who first managed each).

### 0.15.1: Time out, suspend or delete an account
- Administrators can time out (1 hour to 30 days), suspend or delete an account, never an Administrator's. Its logins
  and bridge keys end at once; the person is told by mail and at the login.
- Their sessions go on; the dashboard sends people to an Administrator if the Session-Manager is kept out.
- Migration V20 (`users.blocked_*`).

## Phase 14: More Themes
26 themes in groups, each light and dark, and a font per theme; Randogeddon Bridge follows both.
Updating: migrations V18 and V19 run by themselves; the font on the bridge's page needs bridge 0.14.4 or newer.

### 0.14.6: Where the font shows, for every font
- Any font can show as it is made (the default), in all text, or in the headings only. Migration V19
  (`users.font_scope` replaces `users.font_everywhere`).

### 0.14.5: Letters change the font one by one; Phase 14 done
- A font change is animated.

### 0.14.4: The bridge follows the font
- The bridge's page shows the account's font, fetched from the dashboard. Needs the new bridge.

### 0.14.3: A font per theme
- Every theme but the default brings a font (25 free ones, SIL OFL or Apache 2.0), loaded only when used.
- A font choice under *Appearance*: the theme's, Randogeddon's original or another theme's. Migration V18.

### 0.14.2: Four more of Randogeddon's own themes
- Midnight, Sakura, Terminal and Sepia, each light and dark.

### 0.14.1: Console themes, in groups
- Eleven themes inspired by consoles and systems: NES, SNES, PlayStation to PlayStation 5, Xbox, Xbox 360,
  Xbox Series X|S and SteamOS; all themes in groups, with a trademark notice.

## Phase 13: Polish and Bug Fixes
What came up testing by hand, then two security scans. Updating: migrations up to V17 run by themselves; set
`GATEWAY_DB_*` and `TRACKER_DB_*` in `.env`; run `infra/auth/setup.py` again, `infra/ports-firewall.sh` on each VM.

### 0.13.19: The second scan's findings on the servers; Phase 13 done
- Every container's log is limited to 5 files of 10 MB.
- `scripts/deploy.sh` deploys a release only from a signed tag; the signers' public keys must be on the build machine.
- Authentik: no login from an address after 10 failed ones, a second factor for Artifact Keeper too, no root worker.
- Servers: restarts for updates (03:00 UTC), Traefik 3.7.19, fail2ban for SSH.

### 0.13.18: A second security scan; its Medium and the tracker's findings
Security:
- The limit of running sessions could be bypassed by reopening or by passing sessions on.
- Live streams end within 30 seconds once the right to them does (part taken, logout, share link off or replaced).
- The login form no longer shows any text from a link, only the server's words.
- The tracker has a database role of its own, no superuser (`TRACKER_DB_USER`, `TRACKER_DB_PASSWORD`; compose service
  `database-roles`).

### 0.13.17: The scan's Low findings
Security:
- The page runs only its own scripts (content security policy).
- No passwords in a session's log or on the game server's command line; recovery codes are stored as a keyed hash.
- Per account at most 10 bridge keys, 20 logins of a kind and 20 live streams; a changed address is told to the old one.
- The bridge's downloads have checksums signed with an SSH key (`SHA256SUMS.sig`, `bridge/signing-key.pub`); signing
  needs a key on the build machine.
- Containers run with `no-new-privileges`; the tracker and gateway without capabilities and with limits.
- Only the host reaches the VMs' published ports (`infra/ports-firewall.sh`); Traefik's dashboard needs a login.
- Archipelago is checked against its tag's commit (`AP_COMMIT`); `scripts/audit.sh` looks for known flaws.

### 0.13.16: The scan's Medium findings
Security:
- Archipelago's processes get only the environment they need, and the gateway a database role of its own that reads no
  accounts (`GATEWAY_DB_USER`, `GATEWAY_DB_PASSWORD`).
- Requests are limited to 256 KB (YAMLs 8 MB, APWorlds 96 MB); a new session to one at a time per user, 100 YAML files
  and 250 slots; the gateway's memory to 5 GB (`GATEWAY_MEMORY`).
- Administrators' rights need a two-factor or Authentik login, never a bridge key; an Authentik login lasts a day.
- With single sign-on, Administrators come only through Authentik with a second factor; the CLI makes neither
  Administrators nor login links then.
- Mails: 10 in 10 minutes and 40 a day per account. After 10 wrong passwords or codes in 10 minutes a login waits.
- Security headers on every answer, HTTP redirected to HTTPS; the host's sshd takes keys only.

### 0.13.15: The security scan's findings
Security:
- A client could get into a session without a password under an item link's group name; the gateway refuses every name
  without a slot password.
- Clients that aren't in a slot yet: frames of at most 1 MiB, 5 minutes and 32 frames, 1024 connections in all.
- Traefik limits new game connections per address (100 at once, then 2 a second; `docker-compose.traefik.yml`).

### 0.13.14: Open points decided
- Languages stay English and German.

### 0.13.13: An ended login shows the login form; folding the playthrough
- A login that ends while the page is open shows the login form.
- Logging out at Authentik ends the login here (its provider has its *Logout URI* now).

### 0.13.12: The bridge for hosted slots, on the command line; Authentik logouts; checks to a slot; the playthrough checked; scroll bars
- The bridge offers hosted slots to Session-Managers and Administrators, and has a command line: `login`, `slots`,
  `relay -session <id> -slot <name> [-port <port>]`, `logout`.
- The bridge quits 10 seconds after its page is closed, unless started with `-no-browser`.
- *Check a location* works *from the slot* or *to the slot* (another world's location holding one of its items).
- The playthrough marks checked steps and counts them per sphere.
- A login through Authentik ends with the Authentik session (back-channel logout; set by `infra/auth/setup.py`).
  Migration V17 (`login_sessions.provider_session`). Bridge keys stay.

### 0.13.11: One People
- *Players* and *People* are one *People*: a pill per person, whose panel shows their slots and progress and changes
  their part (`PUT /api/sessions/{id}/people/{user}`). Every slot's files are under *Patch files*.
- A session keeps its last Session-Manager, for Administrators too.

### 0.13.10: Locked slots stay locked, more polish
- The gateway refuses a locked slot's game client until its key is found; its password isn't shown and the bridge
  doesn't offer it. Migration V16 (`slot_passwords.locked`).

### 0.13.9: Pre-releases, locked worlds that place their own items, the generation's progress
- Every release below 1.0.0 is a GitHub pre-release, made by the deploy.
- World Locks 1.1.0: worlds that place items in themselves before the fill (A Link Between Worlds) can be locked.
- Every slot needs a player or *Hosted* before generating.
- A bar shows the generation's progress.

### 0.13.8: The new-session form, invitations
- *Hosted* is a checkbox on the slot's row; players are picked from a searchable dropdown, no longer guessed.
- A YAML whose game has no APWorld gets no slot and is left out; uploading the APWorld makes it one.
- A session that ends cancels its unaccepted invitations and deletes accounts invited only for it.

### 0.13.7: Logging out starts fresh, the ID, the versions
- Without a login, the browser's settings go back to the defaults.
- Administrators see the *Versions* of tracker, gateway, page and Archipelago under *General*.

### 0.13.6: Hosted slots
- Hosted slots, for games that run as a server of their own: without players, on a card of their own. The session's
  players get their patch files, its Session-Managers the whole connection. Migration V15 (`session_hosted_slots`).
- No account can be named *Hosted*.

### 0.13.5: More from the hand test
- APWorlds that import `tkinter` load (the gateway image has `libtk8.6`).
- Session-Managers can't take their own part.

### 0.13.4: The hand test's open points
- Fixed: a session's dashboard was empty below the top card on wide screens since 0.13.2.
- Fixed: phones zoomed into the login form.

### 0.13.3: APWorlds faster, removed by picking
- Uploading, removing and listing APWorlds, generating and starting game servers are faster (Archipelago is compiled in
  the image, about 40 MB larger).
- *Remove…* removes several picked APWorlds at once.

### 0.13.2: From the hand test
- An uploaded APWorld is named after its world folder; one that would replace another asks first, and a game the
  release brings itself is refused.
- The bridge has a build for Windows ARM64.

### 0.13.1: Every picked APWorld, themes to see
- *Upload APWorld…* uploads every picked file, not only the first, each with its result.
- The themes are cards with a preview.

## Phase 12: Randogeddon Bridge
A small app on the player's PC for games that can't do TLS: they connect to `localhost`, it relays over `wss://`.
Updating: V14 runs by itself; to publish the bridge, run `infra/registry/provision.py` again and put its token into WSL.

### 0.12.3: Phase 12 done
- README: *Randogeddon Bridge*, its routes and publishing it.

### 0.12.2.1: Sessions by their ID in the bridge
- The bridge names sessions by their ID.

### 0.12.2: The bridge app
- Randogeddon Bridge (Go) for Windows, Linux and macOS, with its page in the browser on `127.0.0.1`.
  Log in with a key, pick session and slot, *Open* a relay on a free local port; several at once.
- It fills in the slot's name and password. Its page and relays refuse other web pages; the dashboard only over HTTPS.
- The tracker serves the builds under *Your connection*; `scripts/publish-bridge.sh` publishes them to Artifact Keeper,
  and from 1.0.0 on as a GitHub release.

### 0.12.1: Bridge keys
- A key for the bridge, made under *Your connection*: shown once, valid 30 days, only for `/bridge/…`. *Your account*
  lists and ends them; a new password ends them too.
- `GET /downloads/bridge` serves the builds in `BRIDGE_DIR`. Migration V14.

## Phase 11: The Administrators' Account Page
Administrators who log in through Authentik manage their account there; their name and address here follow it.
Updating: run `infra/auth/setup.py` again in Authentik; `OIDC_ACCOUNT_URL` is optional.

### 0.11.2: Phase 11 done
- README and `.env.example`: the Administrators' account, `OIDC_ACCOUNT_URL`, one token.

### 0.11.1: Authentik holds their account
- With single sign-on, *Your account* links Administrators to Authentik (or `OIDC_ACCOUNT_URL`); their name, password,
  address, two-factor login and deletion can't be changed here any more.
- Name and address follow Authentik at every login and at once by webhook (`POST /api/login/oidc/updated`).

## Phase 10: More Themes
Eleven themes, each light and dark, and the mode (light, dark, automatic), stored with the account.
Updating: nothing to set (migration V13).

### 0.10.3: Phase 10 done
- README: *Appearance*.

### 0.10.2: The themes
- Ten new themes: Ocean, Forest, Ember, High contrast, and inspired by Nintendo's consoles N64, GameCube, Wii, Wii U,
  Switch and Switch 2.

### 0.10.1.1: The license
- Randogeddon is under the EraTiem-Network Non-Commercial License 1.0 (`LICENSE`); Archipelago and the libraries keep
  their own licenses.

### 0.10.1: Themes as a setting
- *Your account* has *Appearance*: theme and mode, stored with the account (migration V13).

## Phase 9: Multi-Language
Every page, the server's messages and the mails in English and German, picked under *Your account*.
Updating: nothing to set (migration V12).

### 0.9.4: Phase 9 done
- README: *Language*, and how to add a text or a language. The planned plain port is dropped for Randogeddon Bridge.

### 0.9.3: The server's words
- The server's refusals are codes (`ApiError`: `code`, `args`, `detail`), worded in the request's language.
- Mails go out in the recipient's language, an invitation in the inviting person's.

### 0.9.2: Every page in English and German
- Every page in both languages; names and option values from Archipelago stay as they are.

### 0.9.1: The language setting
- English and German, chosen under *Your account* (*Automatic* follows the browser; migration V12) or on the
  login page; dates, times and numbers follow it.

## Phase 8: The Live Server
The live server is updated with one command from images in our own registry; Administrators log in through Authentik.
Updating: `OIDC_*` in `.env`; `docker login` to `pkg.example.org` with the read-only token.

### 0.8.4: Phase 8 done
- Daily database dumps of Authentik and Artifact Keeper too, kept 14 days.
- `scripts/deploy.sh` tags a release's images with its version and `latest`, any other commit's with the commit and
  `edge`, and cleans up old images (the server keeps the running and the previous ones).

### 0.8.3: Administrators' accounts follow Authentik
- With single sign-on, Administrators need no two-factor login of Randogeddon's own.
- Their accounts no longer delete themselves after inactivity, but when Authentik deletes the person
  (`POST /api/login/oidc/deleted`, `OIDC_DELETION_TOKEN`).
- Versions are `0.<phase>.<step>`, every release tagged.

### 0.8.2.1: Artifact Keeper at pkg.example.org
- Artifact Keeper replaces Zot, Reposilite and the Nexus, for the images and the Maven repositories.
- `TRACKER_IMAGE` and `GATEWAY_IMAGE` replace `IMAGE_REGISTRY` in the compose file.

### 0.8.2: Administrators through Authentik
- With `OIDC_ISSUER` set, members of `OIDC_ADMIN_GROUP` are the Administrators and log in through Authentik (OpenID
  Connect), no longer with a password. Players keep their name and password; without it nothing changes.
- `randogeddon admins --login <person>` prints a one-time link (15 minutes) for when Authentik can't be reached.
- Migration V11; `login` and `login-problem` are reserved session IDs.

### 0.8.1: The live server
- The build infrastructure in `infra/`: Zot for the images, Reposilite for Maven, Authentik for the logins.
- `scripts/deploy.sh` builds, pushes, dumps the database, switches the server and checks it; `--rollback` goes back.
  Images come from `IMAGE_REGISTRY` with `IMAGE_TAG` and `GATEWAY_TAG`.
- A daily database dump (`scripts/backup.sh`, `randogeddon-backup.timer`), kept 14 days.

## Phase 7: Patch File Downloads
Players download their slots' files from the seed; Session-Managers and Administrators every slot's.
Updating: nothing to set.

### 0.7.3: Phase 7 done
- Only the README and the to-do list.

### 0.7.2: Patch file downloads in the web app
- Downloads under *Your connection*, every slot's in the panel.

### 0.7.1: Patch file downloads
- A slot's files (ROM patches, mods) at `GET /api/sessions/<id>/files`, finished sessions' too: for its players,
  Session-Managers and Administrators, not for support or watchers. Never the multidata, a spoiler or readable text.

## Phase 6: Roles: Administrators, Session-Managers, Support and Watchers
Every user can create sessions and manages them; support, watchers and share links per session. Updating: V9 and V10 run
by themselves; existing sessions have no Session-Manager until an Administrator adds one.

### 0.6.4: Phase 6 done
- Only the README and the to-do list.

### 0.6.3: The web app for every role
- The panel (`#/manage`; `#/admin` still works) is everyone's: their sessions, *New session*, and each session's
  *People*. *General* is the Administrators'.
- The share link's page is `#/watch/<token>`; `manage` and `watch` are reserved session IDs.

### 0.6.2: Support, watchers, share links
- Support gives items, checks locations and free hints, logged and shown in the feed; no release or collect.
- Players can add and remove watchers.
- Share links show a session read-only without a login; a new link replaces the old one. Migration V10.

### 0.6.1: Administrators and Session-Managers
- The admins are *Administrators* now and reach everything.
- Every user can create a session, is its *Session-Manager* and gives others a part in it. How many may run at once per
  user is a setting (default 1).
- Sessions are managed under `/api/sessions/…`; `/api/admin` is the Administrators'. Migration V9.

## Phase 5: Proper User Management
Accounts belong to people: invited by e-mail, with two-factor login (required for admins). Updating: `MAIL_*` and
`TOTP_KEY` in `.env`; existing logins stay, admins set up two-factor login at their next login.

### 0.5.4: Phase 5 done
- Only the README (how to update) and the to-do list.

### 0.5.3: Two-factor login
- Two-factor login (TOTP) with 10 recovery codes: required for admins, optional for everyone else.
- The secrets are encrypted with `TOTP_KEY`, or a key file in the tracker's state volume.
- `randogeddon admins --reset-2fa <person>` turns it off for someone who lost device and codes. Migration V8.

### 0.5.2: Sign-up, users, settings
- An invitation's link opens the sign-up: name, password and deletion period.
- Admin panel, *Users*: every account, invite by e-mail, send a link again or to another address; the new-session form
  invites too.
- *Your account* (`#/settings`): name, password, e-mail address (confirmed by a link) and deletion period.
- Login with the name or the e-mail address. `settings`, `invite` and `email` can't be session IDs.

### 0.5.1: Accounts of people
- Admins invite people by e-mail; the link works once, for 7 days.
- Accounts delete themselves 2 weeks to 1 year after the user's last session, or never; a mail warns 14 days before.
  Sessions keep the names their players had.
- Mails through SMTP (`MAIL_*`, `MAIL_ADDRESS` for an internal address); without a mail server they go to the log.
- New names no longer get a generated login; `randogeddon logins --create <name>` makes one for local use.
- Migration V7.

## Phase 4: Multiple Sessions

### 0.4.4: Phase 4 done
- Only the to-do list.

### 0.4.3: Reachable from outside
Changed:
- Every session's game server is at `<id>.<BASE_DOMAIN>:443`, with a wildcard certificate: needs Traefik v3 and a cert
  resolver with the DNS challenge (`TRAEFIK_DNS_CERTRESOLVER`, default `letsencrypt-dns`). `SESSION_ID` is gone.
- `docker-compose.proxy.yml` for a Traefik on another machine.

Fixed:
- A gateway restart could leave a running session stopped; a stop right after a start hung the controls.
- Game clients through Traefik got a 404.

### 0.4.2: Picking sessions, links
- Every view has a link of its own and survives a reload.
- After the login the only running session opens, else the user's sessions are listed as cards; the top card switches
  between them.

### 0.4.1: Several sessions at once
- Sessions have an ID, chosen when created: their address `<id>.<domain>` and name in the API. Migration V6 gives
  existing ones `s-<seed>`.
- The gateway runs one MultiServer per session on `AP_PORTS` (default `38300-38303`, four at once). Files are in
  `data/sessions/<id>/`, older ones are moved there; a deleted running session's go to `data/old/`.
- API per session: `/api/sessions/<id>/…` and `/api/admin/sessions/<id>/…`. Players see their sessions, admins all.
- Removed: the CLI deploy (`deploy-seed.sh`, `generate.sh`, the `generate` service, `session.yaml`, the `AP_*` hint and
  release options).
- `randogeddon admins --create <name>` makes the first admin; `randogeddon slots <id>` and `randogeddon sessions`.

## Phase 3: Admin Panel

### 0.3.5: Phones, checked uploads, mixed locks
- Uploads that aren't player YAMLs, and APWorlds that don't load, are refused with the reason.
- *Mixed* locks: each slot open, left to chance or locked. At least one slot starts open.
- Cheats offer only slots and locations left to check; long dropdowns have a search.

### 0.3.4: Finishing, past sessions, spoiler log, cheats
- A session ends 2 minutes after every slot is done, or by an admin; then it is read-only and its game server stops.
- It can be reopened within 14 days unless it was completed (100 %).
- Past sessions are archived and deleted after `SESSION_RETENTION_DAYS` (default 90, `0`: never), unless an admin
  disabled that for one.
- The spoiler log, searchable: for admins any time, for players once the session is finished.
- Cheats for admins: give items, check locations, release, collect, free hints; logged and shown in the live feed.
- Migration V5.

### 0.3.3: APWorlds, random locks, tooltips
- A **player** is a person with a login, a **slot** is one YAML, the **game** its title; "world" is now "slot".
- Random locks: set how many slots start open.
- APWorlds in the admin panel: upload, remove and try them per Archipelago release (`data/apworlds/<release>/`);
  those in `custom_worlds/` count for every release (mounted at `/custom_worlds` now).

### 0.3.2: Sessions in the admin panel
- Create a session from uploaded YAMLs in the admin panel, with players, locks, hint and release options; one at a time.
  Deleting it moves the seed and its save to `data/old/`; the logins stay.
- A session keeps its Archipelago release.
- World Locks is part of the gateway image; `scripts/build-apworlds.sh` is gone.

### 0.3.1: Admin panel
- Admins: `randogeddon admins --grant <person>` (`--revoke`; without an option, the list).
- The panel shows the game server's state and live log, starts, stops and restarts it, and has its console.
- The gateway runs MultiServer itself, so a tracker restart no longer drops players, and a crashed one starts again. The
  `archipelago` container is gone.
- Updating: `sudo chown -R 1000:1000 data`, and set the new `INTERNAL_TOKEN` in `.env`.

## Phase 2: User Login

### 0.2.1: Login, slot passwords, the gateway, the native build
#### Login
- The dashboard needs a login: `docker compose exec tracker randogeddon logins` creates them for `session.yaml`'s people
  (`--reset <person>` for a new password). Logins last 30 days; failed ones are rate limited.
- Every slot has its own password, shown under *Your connection*; `randogeddon slots` prints them.
- New service `gateway`: game clients connect through it and it checks the slot's password. MultiServer is no longer
  published; the room password `AP_PASSWORD` is gone.
- New service `postgres` (`POSTGRES_PASSWORD` in `.env`).

#### Native build
- Tracker and gateway are GraalVM native executables (Linux, `x86-64-v3`); `kotlin.Dockerfile` replaces
  `tracker.Dockerfile`.

## Phase 1: Basic Tracker

### 0.1.2: Randogeddon
- The project is called Randogeddon now: images, compose project, package and dashboard.
- `BASE_DOMAIN` and `SESSION_ID` replace `AP_HOST` and `TRACKER_HOST`.
- Updating: `docker compose -p archipelago down` before the first deploy; the dashboard's history starts fresh.

### 0.1.1: Kotlin tracker, Compose dashboard, World Locks
#### Tracker
- The tracker rewritten in Kotlin (was Python).
- The dashboard is a Compose Multiplatform web app, installable as a PWA: player cards, live feed, hints with filters,
  person view, play time, connection log, light and dark theme.

#### Locked worlds and people
- `World Locks` APWorld: worlds that start locked until their key is found elsewhere (option `early_keys`).
- `session.yaml` groups worlds by person; hint switches `AP_POINT_HINTS` and `AP_AUTO_HINTS`.
- `scripts/demo.sh` runs an example session.

#### Server
- Archipelago 0.6.8 in Docker, scripts to generate and deploy, Traefik routes.
