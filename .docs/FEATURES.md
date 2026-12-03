# Randogeddon: what it does

A compact reference of the rules, limits and settings. The README has the overview; the app explains its own buttons
(every option has an ⓘ).

## Sessions and their game servers

The gateway generates a session's seed itself (`Generate.py`, into `data/sessions/<id>/`), in the background: the
creation page can be closed. Once the seed is there, the tracker sets the session up and its game server starts.

```mermaid
stateDiagram-v2
  [*] --> Starting: created
  Asleep --> Starting: a player connects (if there is room)
  Starting --> Running: MultiServer listens
  Running --> Asleep: nobody played for "Sleep after" (unless kept running)
  Running --> Crashed: MultiServer ended on its own
  Crashed --> Starting: again after a pause (1 s, doubling up to 30 s)
  Crashed --> GaveUp: 5 times in a row, each within a minute of its start
  Running --> Stopped: Stop (panel), or the session finished
  Asleep --> Stopped: Stop (panel)
  Stopped --> Starting: Start (panel)
  GaveUp --> Starting: Start (panel)
  GaveUp: Gave up
```

- **Game servers at once** (*Users*, default 8; empty: no limit) counts starting, running and crashed ones (a few
  hundred MB each). **Sleep after** (*Users*, default 30 min; 0: never): a game server without players saves and
  stops; its first player wakes it (and waits): a `Connect` with a slot's right password, nothing else. The tracker and hosted slots don't count as players. A server stopped
  by hand, given up or finished isn't woken that way. *Keep running without players*: an Administrator's switch.
- At the gateway's start (a deploy) none runs: every session sleeps until its first player.
- Generations at once: the cores less one (`GENERATIONS_AT_ONCE`); one longer than `GENERATION_MINUTES` (60) stops.
- Progress is saved continuously (`AP_<seed>.apsave`); `docker compose down` / `up -d` keeps it.

## Creating a session

In the Management panel (the gear button), *New session*; whoever creates it is its Session-Manager.

- **ID:** lowercase letters, digits and `-`, starting with a letter, no unwanted words; it's the game server's host
  name, so it can't change. A free one is suggested.
- **YAMLs:** one per slot with a unique `name:`; at most 100 files and 250 slots. A file that isn't a player YAML is
  refused with the reason; a game without its APWorld becomes a slot once the APWorld is there.
- **Who plays each slot:** one or more accounts (a slot played together); new players invited by e-mail right there
  (a link for 7 days; until they sign up they show as their suggested name or `Invited-…`, never their address).
  - *Open to all*: every player of the session (anyone named for any slot) plays it, on a card of its own,
    *Everyone*.
  - *Hosted*: a game with a server of its own that its players join. It starts open to all (they get its patch files
    and, hosted here, the bridge's tunnel; never its password); unticked, only the named players get it. Its
    Session-Managers get its whole connection. A hosted Minecraft Dig slot can have its server run here (an
    Administrator's tick, *its server here*).
  - Every slot is played by someone, hosted or open to all.
- **Locks:** a checkbox *Use locks*; each slot is set open, locked or left to chance. A bar says how many slots start
  open *at least* in all (from 1, or from the slots set open, up to all the random ones but one; up to all of them when a
  slot is locked for sure): the session picks a number from the bar's value up to its end, or, ticked, from the bar's
  start. *SyncLock 1, 2, …* (a drop-down per slot that grows by itself) lets slots open together with one key; a slot of
  a group of two keeps its group, and *Generate* waits while a SyncLock has a single slot. *Keys*: the least and most per
  locked slot (1–16, picked per slot by chance in the range; any one key opens the slot), and a slot's own number.
  The locks' progression balancing and accessibility; *Early keys*. At least one slot starts open. See *Locked slots*.
- **Options:** hints and release mode; *Plando* (which kinds of a YAML's hand-made plans are used; the rest ignored);
  *Generation*: *No progression balancing*, *Race mode* (no spoiler log).
- **A seed generated elsewhere** (Administrators): the Launcher's `AP_<seed>.zip`, up to 64 MB. Checked before use
  (only a seed's files, one `.archipelago`, at most 1,000 files and 512 MB unpacked; its multidata read with
  Archipelago's restricted loader, no code runs); rewritten from what was read. No locks, no generation; its files
  for the players are the zip's, unchecked.

## A running session

- **Ending:** 2 minutes after every slot reached its goal or was released, with a countdown (*End now*, *Cancel*). A
  Session-Manager can *Pause* (not every check done) or *End* (100 %). The game server stops and stays stopped; the
  dashboard is read-only from then on.
- **Reopening:** within 14 days, unless it was completed, while a game server is free.
- **Finished sessions** keep their files and their last dashboard (`session_snapshots`); deleted by hand or
  `SESSION_RETENTION_DAYS` after the finish (90; 0: never), unless *Disable auto-deletion*.
- **Deleting** a running session moves its files to `data/old/`; a finished one's go for good. Accounts stay.
- **Slots** (*Edit slot:* in the panel; Session-Managers, Administrators): its players, *Open to all* and *Hosted*
  changed while it runs; late invites. Whoever loses a slot loses its connection: a new password, the gateway closes
  its connections; left without any slot, the open-to-all slots' too. An account timed out, suspended or deleted
  loses the slots only it played the same way. *Hosted* on asked once, off asked twice (a server hosted here stops).

## The spoiler log and the logic

- **In stages:** the seed comes with a spoiler log without its playthrough (level 1), so the session starts at once.
  The gateway then generates level 2 (the playthrough) and 3 (the paths) in the background from the kept inputs;
  a level replaces the one before only if it places every item the same. Nothing waits for them but a hint's *next
  in playthrough* (offered from level 2 on; until then a hint names a copy by chance). These runs share the
  generations' places, leave one free, and a level-3 run pauses for a new session.
  A playthrough Archipelago can't reduce lists every progression item in order instead (`spoiler_run.py`).
- **The spoiler page:** from the seed on what it was made with (its settings, each slot's options, what the games
  noted) and where every item lies (a row a location, checked ones marked; by slot, searched, a page at a time); by
  tabs of their own once worked out: the playthrough sphere by sphere (checked steps marked, 100 of a sphere at a
  time), and the paths (a location's regions from the start); and the log as text, 300 lines at a time, searched on
  the server. Administrators, Session-Managers and support any time, a running session's behind a warning (on the
  panels' buttons and on the page itself, asked once a browser tab); players and watchers once it's finished.
- **The logic** counts each slot's available checks: the seed generated again up to the fill (`logic_run.py`), kept
  running from the game server's start until as long after it sleeps as the game servers wait (at least 10 min).
  It names the locations, too: a slot's panel lists them first. The last counts show while it doesn't run. Not for
  seeds from elsewhere, races, or a changed APWorld. Available means reachable by the game's rules with what the
  slot has: its items as the seed classed them, its starting items, and the World Keys found (an opened world has
  its real counts and map). At its build the logic replays the seed's own order against the rebuilt rules: a slot
  whose rebuild doesn't fit keeps its numbers and map, under a warning nobody overlooks (its pill framed, a banner
  above its checks and its map, its reason in the panel's logic section). The reason is for Session-Managers,
  Support and Administrators: everyone else, share links too, sees the warning without it (it may name a location).
  It also says whether each slot's goal is in reach with what it has now (its world's completion condition; not with
  what it could still find in its own world): the slot's finishable pill. A world whose condition fails there has
  none, said once in the logic's log.

## The Management panel

- **A session:** its state and actions, *People* (parts: Session-Manager, support, watcher; the share link),
  *Slots*, *Patch files*, *Minecraft*, the logic, cheats, the game server (start, stop, restart), the console, and
  *Logs* as tabs (the game server's, the spoiler run's; the logic's and the Minecraft servers' for Administrators),
  each only for whoever may read it.
- **Cheats:** give an item, check a location (from the slot, or to it: another world's location holding its item),
  release, collect, free hints (only with *Cheat hints*; one place, a copy neither checked nor hinted). An item's
  hint names *only the slot* whose world holds it (the default; a picker, kept by the browser) or *slot and
  location*: only the slot is the tracker's own (a server message in every client's chat, a feed line and a row in
  the hint log without a location; the copy is remembered, its location never sent out), and a hint with the
  location, which takes such a copy first, turns that row into the full one. For a locked
  slot: *Unlock* (its key's location checked in its world; the lock says the server did) and *Hint its key*, with
  the same toggle: one of its keys neither found nor hinted (any one opens it; a SyncLock's key is hinted once, naming
  every world it opens), only the slot ("Hint: the key to … is somewhere in …'s world.", a hint row and the lock
  without a location; refused without the spoiler log's placements) or slot and location (Archipelago's hint). Every cheat is logged with who did it and shown in the feed. Support has items, checks and hints, and
  sees the spoiler log's run (restarting it is the Session-Managers').
- **The console:** MultiServer's commands (`/players`, `/send <slot> <item>`, `/hint`, `/release`, `/collect`); a
  line that would set a password isn't passed on. There is no `!admin` from a game client.
- **Administrators** also get *Users*, *Archipelago* (APWorlds), *Game icons*, *Tracker packs* and *Versions*.

## APWorlds

Per release, in `data/apworlds/<release>/`, uploaded in *Archipelago* (Administrators). An upload is checked (a zip with
one world folder, named after it, loaded by the release): one that doesn't load, or a game the release brings, is
refused. Replacing asks first. An APWorld of another release can be tried (*untested here*). Files in the server's
`custom_worlds/` count for every release.

## Tracker packs

A game's PopTracker pack (a zip, up to 64 MB) shows that game's own maps for its slots, coloured by Randogeddon's
logic or by the pack's own (PopTracker's, below). Uploaded in *Tracker packs* (Administrators), kept by the gateway in `data/trackerpacks/<id>/` (the zip, the
map images of the variant in use, and `pack.json`, which the tracker reads); `<id>` is the pack's `package_uid` (or
name) and version. An upload is checked (a zip with a `manifest.json` that names the pack, at its top or in its one
folder; no path out of it; at most 5,000 files and 512 MB unpacked; JSON (`.json`, `.jsonc`) and Lua files up to
8 MB, images up to 32 MB) and refused with the reason; the same pack and version again asks before it is replaced (its
game stays, it is out of use until switched on again). A pack prepared by an older gateway is prepared again by itself
(at the gateway's start and when the packs are listed), its game, variant and use kept; until its game's locations
can be read it keeps what it has.

- **Its game:** suggested by the pack's `game_name` where an installed game of the newest release is named so
  (exactly, else ignoring case), marked *suggested* until confirmed; chosen from the installed games where there is
  none, or to change it. Its checks are counted with the game shown: *places n of m checks* (the game's locations a
  place stands for), with how many of the pack's checks found no location.
- **Its variant** (where the pack has several): the first with maps, unless another is chosen. A variant's files are
  taken before the root's.
- **In use:** switched on by hand (that confirms the game), off after an upload; one pack per game, so switching one
  on switches another of the game off. *Delete* asks once more and removes its directory.
- **What is read:** the maps (`maps.json` or `maps.jsonc`: name, image, `location_size`,
  `location_border_thickness`) and the locations (their sections, places on the maps, `ref` and `parent`), in the
  files its Lua names (`Tracker:AddMaps("…")`, `Tracker:AddLocations("…")`) or else the JSON files that look like
  them; comments, trailing commas and numbers written as strings are fine. Only PNG, JPEG, WebP and GIF images (by their bytes), up to 25 megapixels; a map without
  one is kept without its image. Its Lua is never run; its ID table (`LOCATION_MAPPING`, or `Locations.MAPPING` as
  Ship of Harkinian's pack names it; numeric IDs and `@…` sections) is read as text. A section is linked to the game's location by that table, else by name (the section's,
  the location's where it is alone, or `Location - Section`, `Location: Section`, `Location Section`). What wasn't
  taken is in its notes.
- **A slot's map:** the pack in use for the slot's game, its places with only that slot's checks, and the slot's
  locations no place has; from a finished session's archive too. With it, the pack's tabs (its layouts' `tabbed`
  nodes) and the maps each shows, and for each check the section it stands for (`@Location/Section`).
- **The pack's own logic** (`GET …/player/<slot>/pack/logic`): PopTracker itself, an unchanged release in the
  gateway's image, runs the pack for a slot that is looked at, only while its session's game server runs (it is never
  started or woken for it; it ends when the game server sleeps or stops, 10 minutes after the last look, or to make
  room). Per check the pack's level (not reachable, inspect only, sequence break, reachable; PopTracker's partial and
  cleared count as reachable), the checks the pack hides (its visibility rules), the map the pack switched to last
  (`Tracker:UiHint("ActivateTab", …)`, nested tabs as one burst: the last that shows one map, else the first map of the
  last that shows several), when it last reported, and its status in one line (running, starting, or why not: no
  PopTracker, no pack, the game server not running, too many in use, it failed and is tried again a minute later, the
  gateway not answering). PopTracker connects to the gateway alone, on 127.0.0.1 with a key of its run; the gateway
  connects on as a tracker of the slot with the room's password and passes on only what a tracker asks for (no check,
  chat, data storage write, bounce or status of the pack's Lua reaches the game). It is no player: it doesn't keep a
  game server awake, shows as nobody playing and adds nothing to the feed. Not on a share link. Shown on the slot's
  game map (*The dashboard*).

## Game icons

A game's icon (its own picture, uploaded by an Administrator in *Game icons*) is shown wherever the game's rounded
square with its initials was: the players' slot rows, the person and slot dialogs, the connection's slots, the slot
rows of the panel, the game picker; a locked slot's icon is greyed and faded; a game without one (or while it loads)
keeps its initials. Feed lines show the icon of their slot's game (where the item was found, the hint's finder, the
goal's slot) where it has one. The section lists the games of current and past sessions without an icon, each with
its upload, takes a game typed in, and replaces or removes an icon (removing asks once more).

- **What is taken:** PNG, JPEG, GIF or WebP, told by its bytes (never by its name; an SVG never), whole (nothing after
  its end, not cut off), 16 to 2048 pixels each way, up to 4 MB. The panel first makes it 128 pixels on its longer
  side (a smaller one goes as it is; a GIF its first frame), the size every view draws it at or below.
- **Kept** by the gateway in `data/gameicons/`: each picture named by its hash, `index.json` naming each game's (by
  its name as the sessions have it). The tracker reads them (mounted read-only) and serves `api/gameicons` (which
  games have one) and `api/gameicons/<hash>` (to everyone logged in), kept by the browser and asked again by its ETag.

## Hints and locked slots

- **Point hints:** *Points per check* (1), a hint costs *Hint cost* % of the slot's locations (10 %, 0: free).
  **Automatic hints:** games that hint by themselves. Both switched per session (`archipelago/serve.py`); with both off
  the dashboard hides hints.
- **Locked slots** (the Lockageddon APWorld, slot `Lockageddon`): every key is an item of the Lockageddon slot with a
  location of its own, which holds an ordinary item of the pool, so no other game gives up a filler and every seed stays
  completable. Any one of a slot's keys opens it; a SyncLock's key opens all its slots. A locked slot can't connect
  (`SlotLocked`), has no password and no files until a key turns up; the gateway sees that within 10 s. Keys show as
  "Key to …", with a game's own word where it has one (*Boat* for The Wind Waker; *Keys to A and B* for a SyncLock;
  *Key 2 to A* with several keys); the game clients see `Lockageddon Key 3` (`Boat 3`).
- **Handed-out items:** when a key is found (or given by *Unlock*) the tracker has the game server check the key's
  location (`/send_location` by number, once; a game server that was down gets it again when it starts), which sends
  the item in it to its player. The feed shows it as *{item} for {player}, handed out for the key to {slot}*, the
  Lockageddon slot's own line. Sessions made with World Locks before keep it (its slot `Locks`, a key per world).
- **The lock slot** (`Lockageddon`, or `Locks`) is nobody's: no client connects as it, not even with its password
  (`SlotLocked`), and it can't be given to a player, opened to all or hosted.

## Logins and roles

- **Accounts** belong to people: invited by e-mail (7 days); a name of 3–32 characters (letters, digits, `_`; not
  reserved like *Admin* or *Hosted*; no unwanted words); a password of 12+ characters (Argon2id) that isn't
  obvious (below); an auto-deletion period. Every password field has an eye that shows what was typed. Logins last 30 days; logins are limited (5 sign-ups a minute per address, 10 wrong passwords or codes in
  10 minutes per account, the password change and the two-factor settings included); 10 mails in 10 minutes, 40 a
  day per account (a refused invitation or address change counts too).
- **A new password** (at the sign-up, the settings' change, a reset) needs its length, 12 to 256 characters, and no
  kinds of characters. Refused, whatever its case: the account's name or the part of its address before the `@`
  inside it (from 4 characters on); one character or a pattern of up to 4 repeated throughout; a run along the
  digits, the alphabet or a keyboard's rows (QWERTY, QWERTZ), either way; one common word (a list of 111, with the
  usual letter swaps undone) with only digits, symbols or itself around it. A phrase of several words passes, also
  with a common word among them. Existing passwords are not looked at.
- **A forgotten password** (the login page, where a mail server is set): the name or address is typed, the
  account's address is shown partly hidden (`m•••@p•••.me`) and has to be typed in full; only then a mail goes
  there, with a link that works 15 minutes and once (3 mails an account an hour, 10 tries a network address). The
  link's page sets the new password; every login of the account ends (bridge keys too, and one waiting for its
  two-factor code), a second mail tells of the change, and two-factor login stays. Nothing tells whether an account exists: an unknown name gets a made-up
  hidden address (the same each time), and the answer after the address is always the same. Not for accounts that
  log in through single sign-on only, kept-out ones, or invitations not yet taken.
- **Two-factor login** (TOTP, 10 recovery codes). Secrets encrypted with `TOTP_KEY`.
- **Administrators** come from Authentik (only a login through it acts as one). Without Authentik there are none,
  unless `ADMIN_PASSWORD_LOGIN` is set (local testing, the demo): then by password and two-factor.
- **Roles:** Administrator (everything), Session-Manager (their session; every user can create one, as many at once as
  *Sessions per user* allows, 0 to 20), support (items, checks, hints, the spoiler log), watcher (follows), player.
  A session keeps its last Session-Manager.
- **Keeping someone out:** time out (1 hour to 30 days) or suspend, with a reason; their logins end, their sessions go
  on. *Delete account* removes login, address and settings; sessions keep the name.
- **Slot passwords:** one per slot, generated with the seed; printable ASCII without spaces, quotes or backslashes. The
  gateway checks every `Connect` (`InvalidPassword`, `InvalidSlot`). Before its `Connect` a client gets 1 MiB frames,
  5 minutes, 32 frames and 32 packets (only `Connect` and `GetDataPackage` are passed on); at most 1024 wait at
  once (32 per address), a sleeping game server's wake included. Each game server has a room password of its own
  that the gateway puts in a checked slot password's place: past the gateway nobody joins.
- **Share link** (`#/watch/<token>`): the dashboard read-only without a login, no passwords, no spoiler; as many
  live streams per address as the Administrators set (*Users*, default 20; empty: no limit).

## Randogeddon Bridge

A web page that connects as a client (a tracker built on archipelago.js) takes the session's host name without a
port: it then uses 38281, where the server answers with TLS too (`.docs/OPERATIONS.md`). The bridge is not for
web pages.

For game clients without TLS: the game connects to `localhost:<port>`, the bridge passes it on over `wss://` with
the slot's password. Logged in with a key (*Your connection*, 30 days), it offers the user's slots and, to
Session-Managers, the hosted ones; never a locked one. Command line: `login`, `slots`, `relay -session -slot
[-port]`, `logout`.

- **Minecraft Dig:** a slot hosted here gets a tunnel (`localhost:<port>` for Minecraft 1.19.4's *Direct
  Connection*) over `wss://<session>.<domain>/minecraft/<slot>` with the slot's tunnel key (made from its password;
  players get the key, never the password). The gateway answers the server list while the server sleeps, starts it
  for a join and holds the join until it's ready (~15 s to a minute), then passes every byte. The server connects to
  the session with the slot's password once a player is on it; it sleeps after the idle time (kept by the minecraft
  service), stops with its session's finish, by hand, when no longer hosted, or when its session is deleted. Nothing
  runs without `MINECRAFT_EULA=true` and `MINECRAFT_TOKEN`; `MINECRAFT_SERVERS` at once, each up to 3 GB.
- **Safe:** a key reaches only `/bridge/…`, checked every 15 s with one call (an outage doesn't log out: only the
  dashboard's own "key gone" does), and goes only to the dashboard it was made for (another `-server` is logged out
  for that run); nothing goes out unencrypted but to this computer (`https://`, `wss://`; no redirect followed).
  Relays listen on `127.0.0.1` only, refuse web pages (an `Origin` header) and carry 32 games at most; closing one,
  logging out or an ended key ends its games. A tunnel ends anything that isn't a Minecraft handshake. The page
  answers only on its own address, with its token (no cookie: its link works once, for five minutes; a second start
  gives a new one). At most ten keys an account.
- **Its page:** sessions by their titles (every running one the user plays in or manages, also with only open or
  hosted slots). Closing the page closes the bridge, unless a game is connected: then it quits when the last one
  left (the page says so).
- **Checking a download:** `SHA256SUMS` signed with `bridge/signing-key.pub`; the key's fingerprint is shown under
  *Your connection* (from the web app's own build) and in the README, to check the key by before the signature; the
  bridge's update notice says so. A release isn't published unless its builds are signed with that key.

## The dashboard

The tracker follows each running session as an Archipelago tracker client (one connection per slot) and keeps
everything it hears in the database: the gateway writes every event (`session_events`), the tracker replays them at
its start and keeps a snapshot of each dashboard (`session_snapshots`), so nothing is lost while it isn't connected.

- **By keyboard:** Tab goes through every control, the focused one in a ring; Enter and Space press it, Enter sends
  the form or search it is typed into, the arrow keys move sliders and numbers. A text selection stays in the panel
  it was begun in. The file pickers remember a folder for each kind of file (YAMLs, seeds, APWorlds, tracker packs;
  in browsers that can) and say when a file is too large or can't be read.
- **Its frame:** an open page goes on by itself after the tracker restarted or was away (asking again after 2 s, then
  less often, up to 30 s). Someone with one session is always in it, without a session switch. Logging out says so
  if it didn't reach the server. A login or invitation link is taken out of the address bar once it was used. What
  a player wrote (chat, an alias) arrives as one line without characters that could fake another's.

- **Your connection:** server, slot and password as fields that can't be changed (the server copied as shown, host,
  port or `wss://`); the slot's patch files; the bridge (*Create key*, its downloads; folds away).
- **Overview:** tiles with pills (finished, slots, unlocked, hints, items, links, play time, session).
- **Players:** a card per player with their slots (state, time, pills for received, sent, available, deaths, traps;
  two bars: checks and progression checks), in as many columns as fit, each card into the shortest; *Sort* by name,
  progress or activity. A slot's states: released, complete, goal, locked, online, idle, not started.
  **Finishable:** a pill with the goal's flag drawn hollow directly before a slot's state (in its row, a person's
  panel, the people's page of the management) and before its numbers in its panel, while its goal is in reach with
  what it has now and it is neither done nor locked; greyed out as the last known while the logic doesn't run, none
  where the logic's rebuild doesn't fit its seed. A person's card counts their finishable slots in a pill of its own
  (from one on).
- **Panels:** a player's (totals, slots, open hints, connections, activity) and a slot's, in tabs: *Checks* (available
  now, the rest remaining), *Map*, *Transported items* (sent, received), *Connections*; every list a page at a time.
- **The map:** generated from the logic for every game: its regions as boxes, a tree from its start (one line from a
  box branching off to the boxes first reached from it; where the ways part, each branch in its own colour with its
  own mark, a shape before each of its boxes; a box's other connections as thinner lines in its branch's colour,
  between the boxes and beside each other, passing over the lines they cross; no line across a box, the boxes moving apart
  where more lines pass between two than fit; a branch as high as its own columns are free, no empty room between
  branches), scrolled both ways by its bars or by dragging, sized up over the window and to full screen by its button; a
  big region's locations grouped by their names (`Area: Location`) into boxes of their own, a dozen at the most
  (`{Kind} {Area}: …` merged by the kind, the smallest back in the region's box). Each location a dot:
  checked, open, available now; its name on hover (what it held once checked); filters by state. A region the
  slot's logic can't reach now (one that opens with an item still to come) is marked: a lock, a dashed edge, a
  dashed line into it; not by whom or what. Where the items of which one opens it are known, a lock panel stands
  before it in the tree: a lock and the item's name, or each of the items of which one is enough on a line of its own
  (in full on hover), never where they are (no slot, no check, hinted or not; the server doesn't send that for the
  map). The regions of one box that the same items open share a panel, and the lines to them run through it (also a
  connection from a box that is reached); a region behind the panel of the same items has none of its own. Only where
  the logic runs (as the available checks), kept with the slot while it sleeps.
- **The game's map:** where the slot's game has a tracker pack in use, a switch in the map's header, *Generated |
  Game map*; the game's map shows first, the last choice is kept in the browser (one for all slots; forgotten at a
  logout). Not on a share link. Each of the pack's places is a square on its map's image, in its checks' states by the
  pack's own logic where it runs (*Tracker packs*), else by Randogeddon's. By Randogeddon's: green available now, red
  open, grey and fainter checked. By the pack's: checked as by ours (whatever the pack says), green reachable, yellow
  sequence break (the theme's colour of keys), blue visible only (the pack's inspect; the theme's colour of useful
  items, its blue where that is a green), red not reachable; a check the pack hides isn't shown or counted (a place
  left without a check isn't drawn or listed), one without a level of the pack's is by ours. A square of several
  checks is split into upright strips in proportion (available, sequence break, visible only, open, checked; none
  narrower than 2 px), each square with a dark outer and a light inner edge. The image starts as wide as the view
  (never above its own size), zoomed by buttons (smaller, larger, as wide as the view), panned like the generated map,
  sized up over the window and to full screen; squares keep their size on the image but never get smaller than 10 dp.
  The same filters (*Open* hides squares all checked, *Available now* shows only those with an available check; by
  the pack's logic a reachable one, not a sequence break or one to look at) and legend (by the pack's logic checked,
  not reachable, visible only, sequence break, available now, the middle three only where the map has one).
  - **The pack's logic:** asked for every 3 seconds while the game map is shown (every 15 while there is none), for the
    panel and the map over the window together. *Pack's logic | Our logic* in the header where it runs (the pack's by
    default; kept in the browser, one for all slots; forgotten at a logout). Where it doesn't, a muted line below the
    header says why while it starts, is busy, failed or can't be reached (nothing without PopTracker or a pack, or
    while the game server doesn't run); once it has had something to say, the line keeps its room.
  - **Several maps:** a row of their names, each with its checks available now; one dropdown instead (searchable from
    eleven) where the row doesn't fit in one line of the view's width. The first shown is the first with something
    available. **Follow** beside them (once the pack's logic has run or started for the slot; on by default, kept in
    the browser): the map shown follows the one the pack switches to, as PopTracker does; a map picked by hand stays
    until the pack switches to another; off, it stays where it was put.
  - The chosen map, the switches and the zoom are the same in the panel and over the window. On hover or a tap: the
    place's area and name (a place the pack doesn't name by its area's last part), its checks one a line in their
    state's colour (what a checked one held, and for whom; *sequence break* or *visible only* after the name), a dozen
    at the most. A map without an image (or one that doesn't load) lists its places instead. Below the map, folded,
    *Not on this map: n checks (k available)*: the slot's checks no place stands for, with their states. Decoded
    images are kept for the session (the last six, fewer when they are large).
- **Live feed** (filterable, 50 at a time) and **hints** (filterable); the feed beside the players or below, or
  pinned: a window over the page on every view (moved, folded; its place remembered in the browser).
- **Counts only:** progression counts per slot are its own world's; how many progression items are meant for a slot
  isn't shown (it would tell how much is missing).
- **Layout:** as wide as the window (2 % margins); the feed a quarter of it (440–640 dp).
- **Appearance:** themes (Randogeddon's, and inspired by Nintendo, PlayStation, Xbox and SteamOS consoles; no logos)
  in light, dark or automatic, each with its own font (all under the SIL OFL or Apache 2.0, `/fonts/licences/`).
  Stored with the account. **Languages:** English and German, stored with the account.
- **Install:** a PWA (*Install app* / *Add to Home Screen*); needs WebAssembly GC (Safari 18.2+, Chrome 119+,
  Firefox 120+). The login form is plain HTML, so password managers fill it.
- **Limitations:** each tracker connection posts "X tracking … has joined"; the feed shows the last 500 events.

## Names nobody should have

Names and session IDs are checked against about 9,600 swear words and slurs in 17 languages (`unwanted-words.txt`,
made by `scripts/unwanted_words.py` from LDNOOBW, BadWords and Google Profanity Words, cleaned with FrequencyWords and
first names), part by part, written together and with digits as letters; long words also inside others. It keeps the
obvious out; whoever is refused isn't told which word.
