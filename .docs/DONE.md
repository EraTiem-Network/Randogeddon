# Randogeddon: Done

What each phase and version brought, and the decisions that still matter. The details of each version are in
[CHANGELOG.md](../CHANGELOG.md); this file's long form (findings, tests, how things were tried) is in Git before
2026-12-29. Open points are in [TODO.md](TODO.md).

## Phase 1: Basic Tracker (done)

*One session, run by hand: generate, deploy, watch.*

- Archipelago's MultiServer in Docker, scripts for generating and deploying, Traefik routes
- A Kotlin tracker that follows the room, one tracker connection a slot; a Compose web dashboard, installable (PWA)
- People and their worlds, play time, connection log, hints with filters and switches, hint points
- World Locks: worlds locked until their key is found, seeds stay completable
- A demo session with simulated players

## Phase 2: User Login (done)

*Nobody sees anything of the session without logging in.*

- Logins with Argon2id hashes, session cookies, rate limits; a plain HTML login form, so password managers work
- PostgreSQL for the accounts; users are known by a UUID, the name is only shown
- A password a slot instead of a room password, checked by the gateway in the client's `Connect` packet: no client
  needs a change, and MultiServer itself is never reachable from outside
- The gateway follows Archipelago's network protocol, not MultiServer's code: check it when the protocol changes

## Phase 3: Admin Panel (done)

*The host runs the session from the browser instead of the shell.*

- Sessions created from the players' YAMLs, with locks and hint options; an APWorld library a release
- The game server started, stopped and restarted from the panel, with its log and console
- Cheats (items, locations, release, collect, hints), each logged with who did it and shown in the feed
- Finishing: by itself 2 minutes after the last slot is done, or by hand; can be reopened within 14 days; past sessions
  are deleted after `SESSION_RETENTION_DAYS` unless kept
- The playthrough as a route, hidden until the session is finished (whoever runs it can look earlier)
- The gateway runs the game servers, not the tracker: a tracker restart never drops the players
- A session keeps the Archipelago release it was generated with

## Phase 4: Multiple Sessions (done)

*Several groups play at the same time on the same server.*

- Each session has its own game server, seed, save and state; the dashboard switches between them
- One host name a session under a wildcard certificate, all on 443, routed by the gateway. No paths: many modded
  clients only take host and port
- The session ID is chosen by its creator and is a DNS label

## Phase 5: Proper User Management (done)

*Accounts belong to people, not to a session.*

- Accounts only by an invitation mail (single use, 7 days); no open sign-up
- Automatic deletion of an account, counted from its last session, with a mail before; sessions keep the UUID and name
- Two-factor login (TOTP) with recovery codes; settings for name, password, address and deletion
- Names are unique among active accounts, without regard to case

## Phase 6: Roles: Administrators, Session-Managers, Support and Watchers (done)

*Sessions belong to whoever creates them; people who don't play can follow a session, or help in it.*

- Administrators reach everything, account-wide; every user may create sessions and manages their own
- Support sees the spoiler log and gives hints, items and locations: no release, collect, game server or console
- Watchers see what players see, without a slot; share links show the summary without a login, read-only
- One role besides playing per person and session; a session keeps at least one Session-Manager
- Only Administrators see the user list with its e-mail addresses

## Phase 7: Patch File Downloads (done)

*Players of ROM-based games get their patch files from the dashboard, not from whoever has the server.*

- Players download their own slots' files, Session-Managers and Administrators every slot's; nobody else any
- Never handed out: the multidata, a spoiler, or readable text that could show the way. A ROM is never part of it

## Phase 8: The Live Server (done)

*Updating the live server is one command, from images in our own registry; it holds only what runs.*

- A registry of our own for the images and the bridge's builds, built locally and pulled by the server
- Administrators log in through single sign-on, whose group decides who is one; without it a command prints a login
  link
- `scripts/deploy.sh`: publish, dump, switch, check, `--rollback` (code only: a migration that ran needs the dump)
- A dump before each update and one a day, kept 14 days
- Versions are `0.<phase>.<step>`, each a signed tag

## Phase 9: Multi-Language (done)

*Everyone reads the app in their language.*

- English and German, side by side in the code: a missing text doesn't compile. No other language for now
- Server messages are codes with values, worded in the reader's language; mails go out in the recipient's
- Names from Archipelago (games, items, locations, slots, options) stay as they are

## Phase 10: More Themes (done)

*Everyone picks how the dashboard looks for them.*

- Themes in light and dark, a mode that can follow the device, stored with the account; a test holds every palette to
  the default's readability

## Phase 11: The Administrators' Account Page (done)

*Administrators who use single sign-on manage their account there, not in Randogeddon.*

- No name, password, address, two-factor or deletion panels for them, refused by the server too; changes made at the
  provider arrive by its webhook
- Without single sign-on nothing changes

## Phase 12: Randogeddon Bridge (done)

*Games that can't do TLS connect to `localhost`; the bridge takes them to their session securely.*

- A small Go app with its page in the browser: it opens a local port a slot and fills in the slot's name and password
- It logs in with a key made on the dashboard that reaches only what the bridge needs, never with a password
- Its builds are published with each release
- No unencrypted port for game clients: `wss://` stays the only way in

## Phase 13: Polish and Bug Fixes (done)

*Everything tested by hand, and what comes up fixed.*

- Two security scans, all findings fixed or accepted (0.13.15 to 0.13.19)
- *Hosted* slots, for games with a server of their own; players see only their files, Session-Managers the connection
- A locked slot can't be connected by anyone's client, enforced by the gateway
- The panel's *People* as pills with their own panel; the accounts too; the bridge's part of *Your connection* folds
- The generation's progress bar; several APWorlds in one upload, named after their world folder, a replacement asked
  first
- A game that the release brings itself can't be replaced by an APWorld
- The bridge on the command line, for the computer a hosted game runs on
- Ending a session cancels its open invitations; ending the single sign-on ends the login here
- Diagrams in the documents are Mermaid

## Phase 14: More Themes (done)

*More themes to pick from, grouped, and clear that the console-inspired ones are only inspired.*

- 26 themes in groups, with a trademark notice; the consoles' ones only take their colours
- A font a theme, free licences only, chosen on its own; for headings, all text, or as the font is made

## Phase 15: More Polish (done)

*What the Administrators still miss for the accounts.*

- Accounts timed out, suspended or deleted by Administrators, never an Administrator's; their sessions go on
- How many running sessions an account may have created: a default and an account's own number

## Phase 16: English and German Side by Side (done)

*Every page reads right in both languages, with the themes and fonts there are now.*

- **0.16.1** to **0.16.3** Texts and pages reviewed in both languages; a fresh install starts without errors
- **0.16.4**, **0.16.5** Support sees its sessions in the panel and helps there only; the full log searched on the
  server; user names only `[A-Za-z0-9_]`, reserved and unwanted ones refused (**0.16.9**: a better word list)
- **0.16.6**, **0.16.7** The session ID checked as typed; the generation's steps; a locked slot's files held back
- **0.16.8** An item hint names a copy that is neither found nor hinted yet
- **0.16.10** to **0.16.12** Each APWorld upload as a pill with its result
- **0.16.13**, **0.16.14** The browser's zoom works; a hint's copy at random or the next in the playthrough

## Phase 17: A Repository That Can Be Shown (done)

*What is critical leaves the repository and its history, into a new one.*

- **0.17.1** Server documents, addresses and scan findings moved to a private repository; the history cleaned, every
  commit and tag signed again
- Still the rule: nothing about the servers (addresses, IDs, host paths, service accounts) comes into this repository

## Phase 18: Code Optimization (done)

*The code made leaner and faster where it pays, without changing what it does.*

- **0.18.1** `scripts/measure.sh` and `MEASUREMENTS.md`: measured before and after
- **0.18.2** to **0.18.4** Web files compressed at the build; one look a session for all its streams; a smaller gateway
  image
- **0.18.5** to **0.18.8**, **0.18.11**, **0.18.14** The code split by area, what repeated merged
- **0.18.9** A game server that crashes 5 times in a row gives up; no port pool any more, a limit for how many run at
  once
- **0.18.10** Game servers sleep without players and wake on a connection; hosted slots don't count as players
- **0.18.12** Generation in the background, with cancel and its log
- **0.18.13** How sessions and their game servers fit together, written down
- **0.18.15** Tips can be copied; an invited person's address is shown to Administrators only
- **0.18.16**, **0.18.18** The APWorld library with versions, as the section *Archipelago*

Known limits:
- A generation uses one core: Archipelago's fill is single-threaded

## Phase 19: Generating, Keeping, Showing (done)

*A seed that the Launcher generates generates here too; a session's state kept in the database, and shown better.*

- **0.19.1**, **0.19.2** The page goes to the generation's bar, which says how long it runs and whether it works
- **0.19.3** The spoiler log in stages: the session starts with the plain log, the playthrough and the paths follow in
  the background and are taken only if every placement matches
- **0.19.4** Several generations at once (cores less one); a background run for the paths pauses for a new session
- **0.19.5** Generator settings a session (plando, balancing, race mode): chosen ones, never a raw `host.yaml`
- **0.19.7** A playthrough Archipelago can't reduce no longer costs the later stages
- **0.19.8** Administrators can upload a seed generated elsewhere, checked before anything of it is read
- **0.19.9** The gateway listens to every game server and writes the events down, so nothing is lost while the tracker
  is away
- **0.19.10** Snapshots and archives in the database
- **0.19.11** to **0.19.16** New states, tiles, bars and pills for slots and people. Received and sent items show no
  totals: players shouldn't learn how much is missing
- **0.19.17** Available checks, by a logic process that rebuilds the worlds from the kept inputs; it ends some time
  after the game server sleeps
- **0.19.18** Deaths and traps a slot
- **0.19.19** Cheats for a locked slot
- No Python packages installed for an APWorld (the Launcher installs none either), and no ROM is uploaded to the server

Known limits:
- No available checks for uploaded seeds, races and sessions from before 0.19.3 (their inputs aren't there)
- A world that needs its ROM on the generating machine generates only with its own fallbacks, if it has any

## Phase 20: Hosted Minecraft Dig (done)

*Randogeddon runs the Minecraft server a* Minecraft Dig *slot needs; its players reach it only through the bridge.*

- **0.20.1** Found out how the mod connects and how much memory a server needs
- **0.20.2** The `minecraft` service runs the servers as its processes: a container each would need Docker's socket,
  which is root on the machine. A world a seed, asleep without players, a limit for how many run at once
- **0.20.3** The bridge's tunnel on the session's own address; a server starts when a player joins, not when a client
  only looks at it
- **0.20.4** Its section in the panel. The EULA is accepted by the operator in `.env`. No whitelist: only the slot's
  players reach it, and Mojang's account check stays on
- **0.20.5** Direct hosting is switched on by Administrators only, off by Session-Managers too

Known limits:
- Only Minecraft 1.19.4 with the mod 0.0.11, both fixed in the image

## Phase 21: Floating Panels – Slot & Player (done)

*The slot and player panels lighter, the page as wide as the window, and slots that can be changed while a session
runs.*

- **0.21.1** The panel's logs in tabs; nobody sees the tab of a log they may not read
- **0.21.2** *Open to all*: a slot every player of the session may use
- **0.21.3** A running session's slots edited, people invited late; whoever loses a slot loses its password at once.
  The README cut down, its details in `.docs/`
- **0.21.4**, **0.21.5** New icons; the page grows with the window
- **0.21.6** Player cards in as many columns as fit; the Minecraft servers in an image of their own
- **0.21.7** One slot edited at a time; a hosted server stops with its session; *Unlock* checks the key's location
- **0.21.8** Lighter slot and player panels, *Your connection* reworked

## Phase 22: Maps (done)

*Maps of the slots' games with markers for their checks.*

- **0.22.1** to **0.22.3** Small fixes to the connection, a new session, the panel on a phone; a slot's panel in tabs
- **0.22.4** A map for every game, generated from its regions and logic (**0.22.4.1**: games whose regions aren't named
  with text; `deploy.sh --switch` to published images)

## Phase 23: Full Code Review & Security Check (done)

*Every part reviewed and scanned, the findings fixed or accepted.*

- **0.23.1** The tracker. Forwarded headers count only from `TRUSTED_PROXIES`; no e-mail addresses in the log;
  Administrators by password only with an opt-in setting (**0.23.1.1**: map lines and scrolling)
- **0.23.2** The gateway: limits before a `Connect`, locks that fail closed, clean ends of processes
- **0.23.2.1** Archipelago's code runs as a user of its own; a token of its own for the minecraft service, a room
  password a game server; only a right slot password wakes a sleeping one; `!admin` is off
- **0.23.2.2** to **0.23.2.5** The map over the window; the feed pinned; copies say so; the spoiler page without
  waiting for the playthrough; lighter builds
- **0.23.2.6** to **0.23.2.9** The map marks blocked regions; the spoiler log as views; what the reviews left
- **0.23.3** The bridge: its key is tied to its server, plain connections only to localhost, no unsigned builds
- **0.23.4** The database: roles of their own for tracker and gateway, a network of its own, time limits; mails in the
  account's time zone. The dumps stay unencrypted, by decision
- **0.23.5** The web app: the origin of a request is checked, the `__Host-` cookie, chat text cleaned; a running
  session's spoiler log asks first
- **0.23.6** Archipelago's wrappers and World Locks: opened worlds' keys reach the logic, a rebuild that doesn't fit
  its seed warns; a save that can't be read stops the game server instead of being overwritten; `!getitem` is off for
  everyone
- **0.23.7** Scripts and containers: Python by hash, a release only from a tag signed by a key in `release-signers`,
  and only if the audit finds nothing in our own dependencies
- **0.23.8** What the parts left: slot names Archipelago would change are refused; a logic warning's reason only for
  Session-Managers, support and Administrators
- **0.23.9** A forgotten password reset by mail, without telling whether an account exists; obvious passwords refused,
  no character types required
- **0.23.10** A second TLS port (38281) for web pages that connect as a client; an item hint may name only the slot
- **0.23.11** A slot opens within a second of its key; the save's error said clearly; the map shows every connection
- The findings accepted then: the server pulls images by tag, not by digest; chat lines and events have a size limit,
  no number limit; refusals keep Archipelago's own answers, as clients show them

Known limits:
- The bridge's signing key has no passphrase (a release is built with nobody at the keyboard)
- The bridge's one-time page code is on the browser's command line until the page takes it
- A hosted Minecraft server's folder has no size limit
- Large uploads go as base64

## Phase 24: What Was Noted for Later (done)

*Lockageddon in place of World Locks, the games' maps from PopTracker packs, and what Phase 23 left.*

- **0.24.1** Lockageddon ([its plan](LOCKAGEDDON.md)): SyncLocks, several keys a world, any one opens it, and a
  location a key whose item is handed out. Nobody can connect as the lock slot, not even with its password. Old World
  Locks sessions go on
- **0.24.2** A key hint may name only the slot; a lock on the map names the item that opens it, never its slot or
  location
- **0.24.3** Locks as panels of their own on the map, less spread out
- **0.24.4** The *finishable* pill: the goal can be reached with the items the slot has now
- **0.24.5** Maps from PopTracker packs, uploaded by Administrators and tied to a game
- **0.24.6** More packs read; game icons uploaded by Administrators
- **0.24.7** PopTracker in the gateway's image; game icons fixed on live
- **0.24.8** The pack's own logic on the map through PopTracker, *Follow*, a dropdown for many maps. PopTracker never
  reaches the game server itself, so a pack's code can't act on the game
- **0.24.9** Available checks from the pack's logic, with a mark at the number: only *reachable* counts, not sequence
  breaks; what the pack doesn't place is judged by our logic. Eight PopTrackers at once by default
- **0.24.10** The pack's map fits its frame; a locked slot has 0 available checks and no PopTracker
- **0.24.11** The pack's item grid
- **0.24.12** Long lists load while scrolling; the map as *Generated*, *Mixed* and *Pack logic*; whose available checks
  count is the choice of the slot's players, Session-Managers and Administrators; the generated map in parent panels
- **0.24.13** *Blocked check*: what a check waits for, item by item across the slots; the generated map uses free space
- **0.24.14** Our own connections aren't announced to the players; a failing PopTracker waits before it starts again;
  the *Blocked check* for an item too, as a picture
- **0.24.15** PopTracker gets no certificates and is ended when it asks on its console (it asked for updates without
  end)
- **0.24.16** The *Blocked check*'s picture over the window and in full screen
- **0.24.17** Checks released from that picture
- **0.24.18** The *Blocked check* resolved fully (one at a time a session); a cheat for several items or locations as
  one log entry; the changelog for Discord
- **0.24.19** Routed lines in the picture; Randogeddon's logo; cheats only for available locations; the spoiler lists
  fixed
- **0.24.20** A cheat for many locations goes by ID in one command (by name it held the game server for minutes);
  marking text no longer scrolls the page
- **0.24.21** Names ending in a space work in cheats; a cheat for locations no longer makes the slot look online
- **0.24.22** The slot panel's counts follow the filter

Known limits:
- A full *Blocked check* can't be stopped by hand, and the session's other logic questions wait for a lookup
- A release from the panel still makes the slot look online
- In a very dense *Blocked check* picture many lines run beside each other

## Phase 25: The New Web App (done)

*The web app rewritten with normal web page elements (SvelteKit, TypeScript) instead of a canvas, looking as before.*

- **0.25.1** The audit's findings: advisories accepted until a date in `osv-scanner.toml`, a newer Go
- **0.25.2** Base images by moving labels; the bridge copies the slot's name and `127.0.0.1` (**0.25.2.1**: the
  deploy's port check; theme and mode on the share link's page)
- **0.25.3** The foundation in `web/`: static files served by the tracker, nothing loaded from elsewhere, no inline
  script but SvelteKit's own, allowed by its hash (**0.25.3.1**: SvelteKit 3)
- **0.25.4** The Watch page
- **0.25.5** Login, top card, home, *Your account*
- **0.25.6** The dashboard with the maps, the item grid and the pinned feed
- **0.25.7** The spoiler log and the read-only panel; a theme change fades the whole page at once
- **0.25.8** The panel's actions, the cheats, the *Blocked check*
- **0.25.9** A new session, the Administrators' sections
- **0.25.10** The new app at `/`; `/next` leads there
- **0.25.11** The new session's ID field on a phone

## Phase 26: Rewrite the Server (done)

*Tracker and gateway in Elixir instead of Kotlin, for shorter builds and fewer resources. Python stays only for
Archipelago's own processes and scripts.*

- **0.26.1** The old web app `webApp/` deleted

The gateway:

- **0.26.2** The umbrella `elixir/`: configuration, database, internal API; samples in `contract/` that every side is
  tested against (**0.26.2.1**, **0.26.2.2**: the image's build). A wrong token answers 401 on every internal path
- **0.26.3** Shared folders through a small C helper, since Erlang can't refuse symbolic links when it opens a file;
  processes ended with their whole tree
- **0.26.4** Game servers forked from a process that has Archipelago loaded already (a zygote); they live on if it
  crashes
- **0.26.5** The relay in front of the game servers; a client's message may have 1 MiB
- **0.26.6** Generation and uploaded seeds; the image `minecraft-dig-1.19.4-archipelago`
- **0.26.7** APWorlds, game icons, tracker packs
- **0.26.8** The logic, forked from a zygote of its own
- **0.26.9** PopTracker
- **0.26.10** The hosted Minecraft servers and the tunnel
- **0.26.11** The switch: the gateway's image runs the Elixir release, on Debian 13
- **0.26.12** The gateway's image without Mesa and LLVM, by a `libgbm1` built without its backend
- **0.26.13** Every base image by a moving tag alone, no digests; no errors in the log while waiting for the database

The tracker:

- **0.26.14** Phoenix without LiveView, the web app's files, Ecto migrations that take over a database made by Flyway
- **0.26.15** Accounts and their services
- **0.26.16** The login's and the account's routes and guards
- **0.26.17** Session roles, share links, the gateway's client (**0.26.17.1**: audit fixes; 0.26.17 has no images)
- **0.26.18** The live state of a session (**0.26.18.1**: a fixed Plug; 0.26.18 has no images)
- **0.26.19** Live sessions, streams, archives (**0.26.19.1**: the gateway compresses toward MultiServer again, which
  otherwise warns every player at joining)
- **0.26.20** Creating, managing and finishing sessions; a YAML reader of our own that refuses what it doesn't know
- **0.26.21** The spoiler log, cheats, support
- **0.26.22** Long lists, connections and downloads; less memory for open streams
- **0.26.23** The *Blocked check*, packs and icons; icons up to 4 MB really work
- **0.26.24** The bridge's info, the host's commands, the gateway's database role
- **0.26.25** The switch: the tracker's image runs the Elixir release, rehearsed on a copy of live's data; no native
  image is compiled any more. As fast as the Kotlin one, with more memory

`shared/` to TypeScript, in `web/src/lib/shared/`, each step compared with Kotlin's answers:

- **0.26.26** Texts, themes, fonts
- **0.26.27** Routes, login, account, the Administrators' sections
- **0.26.28** Dashboard, Watch page, spoiler log (**0.26.28.1**: a fixed Mint; 0.26.28 has no images)
- **0.26.29** The Session-Management panel, cheats, a new session
- **0.26.30** Maps, item grid, *Blocked check*: nothing of Kotlin's is left in the web app, whose JavaScript is about
  half as large
- **0.26.31** Kotlin and Gradle deleted; they stay in Git up to `v0.26.30`. `elixir/VERSION` is the only place of the
  version
- After it, without a version: the Discord changelogs moved to `.docs/discord/`, every version since 0.1.1 in them, both
  forum posts made anew; the docs shortened; 0.26.31 measured against 0.26.1
- **0.26.32** The tracker's stop ends the live streams; a CLI link logs an Administrator in as one (the owner's decision:
  who has the host's shell can do more anyway); comments without their Kotlin sources

Known limits:
- Player YAMLs with anchors, aliases, merge keys or a `%YAML` line are refused
- An installation from before 0.19.10 has to be started once with a Kotlin release first
- Of a pack with more than 4,000 items only the first 4,000 are kept
- Without the spoiler log's placements an item hint is Archipelago's own, which names every copy with its location

## Phase 27: What Phase 24 Left (in progress)

*What is stored moves into the database; then what else was left open.*

- **0.27.1** The games' icons in the database, the tracker's own; a deleted session's files stay only where its
  auto-deletion is disabled (the owner's decision)
- **0.27.2** *Complete* only with the goal (else online or idle: the owner's decision), the automatic release told by
  the release mode, dates in the feed, last check and connection, the session switch for Administrators; the changelog
  condensed
- **0.27.3** A session's seed, spoiler log, YAMLs and `room.json` in the database, the folders their working copies; a
  finished slot is one step of the percentages: 100 % are all checks and all goals (the owner's wish)
- **0.27.4** The saves in the database: kept every 5 minutes and at a game server's end, the newer one counts at a
  start; none in the folder never begins a new game while the database has one
- **0.27.5** The uploaded APWorlds and tracker packs in the database, in a dump of their own that is made only when one
  changed
- **0.27.6** The tracker without `data/` and its state volume: the prepared packs through the database, `TOTP_KEY`
  required
- **0.27.7** The feed back to the session's start, from the database; players on a hosted Minecraft server keep the
  session awake, the server's own idle time (5 minutes); the players sorted by slot too, oneself first
- **0.27.8** The *Blocked check* works out the nearest way only, by the fewest items; the whole tree for *show every
  way*
- **0.27.9** The sessions' files and saves in a dump of their own, each dump naming those that belong to it. An event
  the tracker could miss: there is none, every writer waits for the one before (a test holds it)
- **0.27.10** The finishing animation (the logo falls in as a meteor; once in a browser, then by a button) and the
  replay of a finished session as an orbit, a race or the dashboard, for everyone who may see it, by its share link too
- **0.27.11** The finishing animation whenever every slot was done, also with checks left (not only at 100 %)
- **0.27.12** Avatars, each checked on the server by the `moderator` container before anyone sees it (the user: automatic,
  own container); the panel in tabs, *Session Management* and *General*; motion across the web app
- **0.27.13** An effect, a banner and a sound when a slot is unlocked, done or released, caught up at the next visit (the
  user: card plus banner, sound on at first, everyone's, bundled); items as two values, all and progression; the spoiler
  log's checked marks after a session's end too, and the slots a World Key opens; motion slower, a load in more parts
- **0.27.15** A full Blocked check can be stopped; pack maps on share links; packs up to 96 MB; the panel tells when the
  nightly backup failed; the publishing script makes the forge's release too
- **0.27.16** Each game process shut in to its own session's files and network (Landlock and seccomp instead of a user a
  session, which would have taken a privilege or 300 MB a session); World Locks sealed as an `.apworld`; a pack that
  doesn't follow Archipelago is said to, not started over and over; a session's card is titled by its name
- **0.27.17** Replaced APWorlds are kept: a session stays on its versions, a new one can pick an older one. Its logic is
  then a Python of its own: about 170 MiB instead of 12 to 30. The image takes several Archipelago releases (tried with
  0.6.7 beside 0.6.8); live has 0.6.8 alone (the owner, 2027-01-01)
- **0.27.18** A session put together online by its players, each slot by a form of its game's options or a YAML, until
  everyone is locked in. What the players see of each other is set at the start for good, as they rely on it; the slots
  each may add can change (the owner, 2027-01-01)
- **0.27.19** Own hints as a hint mode of the session (points, own picks or none; 2 open at a time a person, over all
  their slots; only the slot that holds it, the owner, 2027-01-01); who is added or invited agrees first; a slot opens
  the moment its key arrives; the YAML view and the form of a slot show the same; the gateway's and the minecraft
  service's roots read-only, their working copies on volumes (a tmpfs would count against their memory)
- **0.27.20** Games whose ROM the server lacks are marked and not picked. Measured: of 0.6.8's 83 games eight don't
  generate without it, though 30 name a file in their settings; the world's own `stage_assert_generate` tells them
  apart. A full Blocked check outlasts a lost connection of the tracker
- **0.27.21** A check pass through the web app on the demo, every page on phone and desktop, light and dark, in English
  and German, as Administrator, support, player and watcher; its finds fixed. Coloured small text in light mode is mixed
  with the text's colour (`--ink` in `app.css`), so every theme reads at 3:1 or more
- **0.27.22** A running session has only its own games' APWorlds: the process it is forked from has Archipelago's own
  worlds alone, each fork adds its games' (`own_worlds.py`). Measured with two APWorlds: 0.2 s a start, 32 to 43 MB of
  its own; the logic answers as before. No inline styles allowed but SvelteKit's one; the spoiler page shows all that
  worlds write; the sessions' refresh reads `sessions` once. A new session has every Plando kind on, and its ways to
  get hints in a table; *About this game* is a button, the game's text gone from the dropdown, an option's text in its
  ⓘ, a random number between two ends (`random-range-5-20`; Archipelago reads none below 0), Progression Balancing's
  picks 0, 1, 50, 99 (the owner, 2027-01-02). The mark's six pips are Archipelago's colours exactly (compared with the
  owner's picture)
- **0.27.23** The generated map's runs of regions stand below each other where it is wider than a window, as tall as
  makes the fewest windows to scroll (measured on 80 of 0.6.8's games); its names can be marked. The Blocked check's
  picture: many lines to shared checks faint, the kept checks apart from their way. A release or collect from the panel
  leaves the slot offline; the mark while the app loads. Available counts only the seed's open checks (a rebuild can
  have more), and a release within a minute of the goal names it in the feed (the owner, 2027-01-02). Tried:
  `publish-bridge.sh` on files already there, a wrong hash in a lock (refused)
- **0.27.14** A page per game: its links, guides, options and YAML template from its world in the newest release (read by
  `game_guides.py`), its APWorld to download, more links by Administrators; a session's management in tabs; the slot
  panel glides to its new size
