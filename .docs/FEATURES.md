# Randogeddon: what it does

The rules, limits and settings. The [README](../README.md) has the overview; every option in the app has an ⓘ.

## Sessions and their game servers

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

- **Game servers at once** (*Users*, default 8, empty: no limit): starting, running and crashed ones count.
- **Sleep after** (*Users*, default 30 min, 0: never): a game server without players saves and stops. A `Connect` with
  a slot's right password wakes it. The tracker and hosted slots don't count as players. *Keep running without
  players* is an Administrator's switch per session.
- One stopped by hand, given up or finished isn't woken by a player.
- After a gateway restart (a deploy) every session sleeps until its first player.
- Generations at once: the CPU cores less one (`GENERATIONS_AT_ONCE`), each at most 60 min (`GENERATION_MINUTES`).
- Progress is saved continuously.

## Creating a session

*New session* in the Management panel (the gear button); whoever creates it is its Session-Manager. The seed is
generated in the background, so the page can be closed; *Cancel* frees the ID again. The slots come from YAMLs, as
below, or from the players themselves ([together online](#together-online)).

- **ID:** 3 to 40 lowercase letters, digits and `-`, starting with a letter. It is the game server's host name and
  can't change.
- **YAMLs:** one per slot, each with its own `name:`; at most 100 files and 250 slots. A game without its APWorld
  becomes a slot once the APWorld is there.
- **Who plays each slot:** one or more accounts (they share the slot), or someone new, invited by e-mail (the link
  works 7 days; until then others see a name, never the address). Every slot needs a player, unless it is open to all
  or hosted.
  - *Open to all*: every player of the session plays it.
  - *Hosted*: the game runs as a server of its own that its players join. They get its patch files, never its password;
    the Session-Managers get its connection. It starts open to all; unticked, only the named players get it.
    A Minecraft Dig slot's server can run here (an Administrator's tick, *its server here*).
- **Locks** (*Use locks*): each slot starts open, locked or left to chance; at least one starts open.
  - *At least open at the start*: the session picks a number from the bar's value up to its end. *By chance*: from
    the bar's start.
  - *SyncLock 1, 2, …*: at least two slots that open together with one key.
  - *Keys*: the least and most per locked slot (1 to 16), or a slot's own number; any one opens it. *Keys early*:
    reachable from the start. Also the locks' progression balancing and accessibility.
- **APWorld versions:** for a game with older versions kept, the newest or one of those.
- **Options:** how [hints](#hints-and-locked-slots) are got (for points, own picks, none), automatic hints, *Cheat
  hints*, release, collect and remaining modes, the Archipelago release,
  *Plando* (which kinds a YAML may use), *No progression balancing*, *Race mode* (no spoiler log).
- **A seed generated elsewhere** (Administrators): the Launcher's `AP_<seed>.zip`, up to 64 MB (unpacked 512 MB, 1,000
  files). It has no locks and no available checks. Its files for the players are passed on unchecked.

### Together online

The players set up their own slots on the website; no files needed. Each one is a card on the sessions' page until its
session is generated.

- **Starting it** sets, for good, what the players see of each other's slots: everything, the games and slot names, or
  only who is locked in. Session-Managers and Administrators see every slot. Also how many slots each may add (1 to 20,
  can be changed), and whether whoever starts it plays too.
- **Taking part:** who is added agrees first (*I'm in*) or declines, which takes them off it; the Session-Managers see
  who did. Who is invited by mail does so at the sign-up: declining makes no account.
- **Slots:** a game, a name (up to 16 characters), and the options in a form from the game's world, with its presets.
  The YAML view is the game's template with these options in it. Changed there, or uploaded, the text is the slot's own:
  the form shows what it sets and writes into it. Editable until one locks in, and again after unlocking.
- **Session-Managers** add and invite people, make others Session-Manager, add, edit and remove anyone's slots (the
  owner then has to lock in again), and lock in for someone.
- **Generating** needs everyone to have agreed, and everyone who plays to be locked in. The locks, hosted slots and
  options are as above, shared between the Session-Managers and saved as they change. If it fails, everything is still
  there.
- One account can have 5 of them started at once; it counts toward the limit of sessions once generated.

## A running session

- **Ending:** by itself 2 minutes after every slot reached its goal or was released (*End now*, *Cancel*). By hand:
  *Pause* (checks left) or *End* (100 %). The dashboard is read-only from then on.
- **Reopening:** within 14 days while a game server is free; not once it was completed (100 %).
- **Finished sessions** keep their files and dashboard for 90 days (`SESSION_RETENTION_DAYS`, 0: for good), unless
  *Disable auto-deletion*.
- **Deleting** a session deletes its files for good; with its auto-deletion disabled they stay (`old/`).
  Accounts stay.
- **Slots** (*Edit slot:*, Session-Managers and Administrators): players, *Open to all* and *Hosted* can change while it
  runs. When someone loses a slot, it gets a new password and its connections close; the same for slots that only a
  timed-out, suspended or deleted account played.

## The spoiler log and the logic

- **In stages:** the session starts with where every item lies. The playthrough and the paths follow in the background;
  new sessions' generations go first.
- **The spoiler page:** the settings, where every item lies, the playthrough sphere by sphere, the paths, and the whole
  log as text, all searchable. Administrators, Session-Managers and support see it any time (a running session's after
  a warning), players and watchers once the session is finished, share links never.
- **The logic** says per slot which checks are available now and whether its goal is in reach (*finishable*). It counts
  what the slot has received, not what it could still find. It runs with the game server and at least 10 minutes
  longer; after that the last counts show. Not for seeds from elsewhere, races, or when an APWorld of the seed is gone.
- **A warning at a slot:** its world couldn't be rebuilt exactly as in the seed, so its counts and map may be wrong.
  Session-Managers, support and Administrators see the reason (it may name a location).

## The Management panel

- **A session:** state and actions, *People* (Session-Managers, support, watchers), *Slots*, *Patch files*,
  *Minecraft*, the spoiler log's run, the logic, cheats, *Blocked check*, the game server (start, stop, restart), the
  console and the logs.
- **Cheats:** give items, check locations (the slot's own, or others' that hold its item; also only the *available*
  ones), release, collect, free hints, and for a locked slot *Unlock* and *Hint its key*. Up to 500 picks at once.
  - Every cheat is logged with who did it and shown in the live feed.
  - Session-Managers give hints only with the session's *Cheat hints*. Support always may, and can give items, check
    locations and unlock, but not release or collect.
  - A hint names *only the slot* that holds the item (the default) or *slot and location*. It takes a random copy, or
    the *next in playthrough* (once that is worked out).
- **Blocked check** (Session-Managers, support, Administrators): which items a check waits for, where they lie and what
  blocks those in turn; or where an item's copies are stuck. As text or picture, with or without the checks' names;
  checks kept in the picture can be released. It gives the nearest way; *show every way* works out the others too,
  *resolve fully* the whole chain (up to 5 minutes, *Stop* ends it). Only while the logic runs; nothing goes to the
  feed.
- **The console:** MultiServer's commands (`/players`, `/send <slot> <item>`, `/hint`, `/release`, `/collect`). It can't
  set a password, and game clients have no `!admin`.
- **Administrators** also get *Users*, *Archipelago* (APWorlds), *Game icons*, *Tracker packs* and *Versions*, and a
  notice when the server's nightly backup failed or stopped.

## APWorlds

Uploaded in *Archipelago* (Administrators) per release, up to 64 MB each. One that doesn't load, or a game the release
brings itself, is refused; replacing asks first. An APWorld of another release can be tried (*untested here*). Files in
the server's `custom_worlds/` count for every release.

A replaced APWorld is kept (*Older versions*): the sessions generated with it stay on it for their logic, Blocked check
and spoiler log, and a new session can pick it. It can be deleted once no session uses it. Uploading the exact file a
session was generated with brings its logic back.

## Tracker packs

A game's [PopTracker](https://github.com/black-sliver/PopTracker) pack shows that game's maps and items for its slots.
Administrators upload it (*Tracker packs*), confirm its game and variant and switch it on; one pack per game is in use.
The same pack and version again asks before it replaces, and is off until switched on again.

- **Limits:** a zip up to 96 MB with a `manifest.json`, unpacked 512 MB and 5,000 files; JSON and Lua files up to 8 MB,
  images (PNG, JPEG, WebP, GIF) up to 32 MB, maps up to 25 megapixels.
- **Matching:** the pack's checks are linked to the game's locations by its ID table, else by name. *Places n of m
  checks* says how many have a place on the maps; what wasn't taken is in the notes.
- **The pack's own logic** comes from PopTracker itself, one per slot whose game has a pack in use and that has checks
  left, while the game server is awake; at most 8 at once (`POPTRACKERS_AT_ONCE`). One that fails is tried again after a
  minute, then after longer pauses (up to 30 minutes). It only reads: no check, chat or status of a pack reaches the
  game. A share link's visitors see the maps too, but never take a busy place.
- **A variant that doesn't follow Archipelago** (no `ap` or `apmanual` flag in its manifest) has no logic of its own: its
  card says so, and its maps are coloured by the session's logic.
- **Which logic counts:** with a pack, a slot's available checks come from the pack. Its players, the Session-Managers
  and Administrators can change that in the slot's panel (*Available by*: *Pack* or *Ours*), for everyone.

## Game icons

A game's picture (*Game icons*, Administrators) stands in place of its initials wherever a slot is shown. PNG, JPEG, GIF
(its first frame) or WebP, 16 to 2048 pixels a side, up to 4 MB; the browser scales it down to 128 pixels.

## Hints and locked slots

- **For points:** *Points per check* (1); a hint costs *Hint cost* % of the slot's locations (10, 0: free).
- **Own picks**, in place of points: *Pick a hint* on the dashboard. A player picks an item one of their slots still
  needs, or a locked slot's key; everyone learns which slot holds it, nobody where. Each player has so many open at a
  time over all their slots (2; 1 to 20, the Session-Managers can change it in *State and control*); one is free again
  once its item is found or its slot is done. Needs the spoiler log, so not in race mode.
- **Automatic hints:** games hint by themselves, beside either. With all of it off the dashboard has no hints.
- **Locked slots:** a locked slot can't connect (`SlotLocked`) and has no password or files until one of its keys is
  found; it then opens at once. A key also hands out one more item, which the feed shows as *handed out for the
  key to {slot}*. Rules, key names and the YAML: [Lockageddon](LOCKAGEDDON.md).
- **The lock slot** (`Lockageddon`, `Locks` in older sessions) is nobody's: it can't be played, given to someone, opened
  to all or hosted.

## Logins and roles

- **Accounts:** by invitation (7 days). A name has 3 to 32 letters, digits or `_`; names like *Admin* are reserved.
  Logins last 30 days. Accounts can delete themselves some time after their last session (a mail warns 14 days before).
- **Passwords:** 12 to 256 characters. Refused are the own name or address in it (from 4 characters on), a pattern of up
  to 4 characters repeated, a run along the alphabet, digits or keyboard, and one common word with only digits or
  symbols around it. A phrase of several words passes.
- **Avatar:** a picture of one's own, cropped round, shown to everyone who sees the person: logged in, or by a share
  link the session's players'. The server checks it alone before (nudity, violence, hate symbols, drugs, self-harm) and
  keeps only a small copy without metadata; a refused one isn't kept. Administrators can remove one and switch uploads
  off for an account.
- **Forgotten password** (needs a mail server): type the name, then the full address of the account. The mailed link
  works once, for 15 minutes; using it ends every login. Two-factor login stays on. Not for single sign-on accounts.
- **Two-factor login:** TOTP with 10 recovery codes.
- **Administrators** come from Authentik. Without it there are none, except for local testing with
  `ADMIN_PASSWORD_LOGIN` (password and two-factor).
- **Roles:** see the [README](../README.md#a-session). *Sessions per user* (0 to 20, default 1) limits the running
  sessions someone created; an account can have its own limit. A session keeps its last Session-Manager.
- **Keeping someone out:** time out (1 hour to 30 days) or suspend, with a reason; their logins end, their sessions go
  on. *Delete account* removes login, address and settings; sessions keep the name.
- **Slot passwords:** one per slot, generated with the seed and checked at every `Connect` (`InvalidPassword`,
  `InvalidSlot`).
- **Share link** (`#/watch/<token>`, made by players, support or Session-Managers): the dashboard read-only without a
  login; no passwords, no spoiler. It is shown once, and a new link replaces the old one. At most 20 live streams per
  address (*Users*, empty: no limit).

| Limit | Value |
|---|---|
| Login, sign-up, password reset, two-factor settings | 5 requests a minute per address |
| Wrong passwords or codes | 10 in 10 minutes per account |
| Avatars an account uploads | 10 an hour |
| Mails an account causes | 10 in 10 minutes, 40 a day |
| Password reset | 3 mails an hour per account, 10 tries an hour per address |
| Connections before their `Connect` | 1024, 32 per address; 5 minutes, 32 frames of at most 1 MiB |

## Randogeddon Bridge

For game clients without TLS: the game connects to `localhost:<port>`, the bridge passes it on over `wss://` with the
slot's password (what the game sends as name and password doesn't matter). Download, key and address are under *Your
connection*. A tracker that is a web page doesn't need it: give it the session's host name without a port
(it then uses 38281).

- **Key:** lasts 30 days, at most ten per account; it only works for the bridge. The bridge offers the user's slots and,
  to Session-Managers, the hosted ones; never a locked one.
- **Command line:** `login`, `logout`, `slots`, `relay -session <id> -slot <name> [-port <port>]`.
- **Minecraft Dig:** for a slot hosted here the bridge opens a tunnel; join `localhost:<port>` with Minecraft 1.19.4
  (*Direct Connection*). The server starts with the first join (15 s to a minute, the join waits) and sleeps like the
  game servers. It needs `MINECRAFT_EULA=true` and `MINECRAFT_TOKEN`; `MINECRAFT_SERVERS` run at once (1), each up to
  3 GB.
- **Safe:** it listens on `127.0.0.1` only, refuses web pages, and sends nothing unencrypted to other computers. At most
  32 games per relay. Logging out or an ended key ends its games.
- **Its page:** closing it quits the bridge; with a game connected, the bridge quits when the last one left.
- **Checking a download:** see the [README](../README.md#randogeddon-bridge).

## The dashboard

- **Your connection:** server, slot and password to copy, the patch files, the bridge with its keys.
- **Overview:** tiles for finished, slots, unlocked, hints, items, links (deaths, traps), play time and session.
- **Players:** a card per player with their slots: state, last check and connection, received, sent and available
  items, deaths, traps, checks and progression checks; sorted by name, progress or activity. *Complete*: the slot's
  goal and every check, 100 %: the end counts as one more check in every percentage. *Finishable* (a
  hollow flag): its goal is in reach with what it has now.
- **Session switch:** in the top card, for whoever sees more than one session.
- **Panels:** a player's, and a slot's with *Checks*, *Map*, *Transported items* and *Connections*.
- **Live feed:** the last 500 events, with a date where another day begins; beside the players, below, or pinned as a
  window over every page. **Hints:** all of them. Both can be filtered.
- **Watchers:** players add watchers and make the share link.
- **Never shown:** how many progression items are meant for a slot.
- **Appearance:** themes in light, dark or automatic, and a font. **Languages:** English and German. Both are kept with
  the account.
- **Install:** as an app (*Install app* / *Add to Home Screen*); it opens offline, without live data.
- **By keyboard:** Tab, Enter, Space and the arrow keys reach every control.

### A slot's map

Three views; a game without a tracker pack only has the generated one:

- **Pack logic:** the game's map from its tracker pack, coloured by the pack's own logic. While that doesn't run, as it
  was last seen.
- **Mixed:** the same map, coloured by Randogeddon's logic.
- **Generated:** made from the logic for every game: the regions as a tree from the start, a dot per location. A region
  out of reach has a lock with the items that open it (never where they lie).

| Colour on the game's map | Meaning |
|---|---|
| Green | Available now |
| Yellow | Sequence break (pack logic) |
| Blue | Visible only (pack logic) |
| Red | Open, not reachable |
| Grey | Checked |

- A square of several checks is split by their states; pointing at it or a tap names them.
- Filters: *All*, *Open*, *Available now*. *Follow* shows the map the pack switches to.
- Zoom, drag, *Auto-fit*, over the whole window or full screen.
- *Not on this map* lists the checks without a place.
- **Item grid:** the pack's items as PopTracker shows them, *Compact* or *All*.

## Names nobody should have

User names and session IDs are checked against about 9,600 swear words and slurs in 17 languages
(`unwanted-words.txt`, made by `scripts/unwanted_words.py`). Whoever is refused isn't told which word.
