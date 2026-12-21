# Lockageddon: the plan

Lockageddon is the locks' new APWorld (Phase 24, see [TODO.md](TODO.md): its entry and the form's rework). This is
the plan, written on 2026-11-29 before anything of it is built. Where it and the code disagree later, the code is
right and this file is mended. Decisions still open are marked `Open:` (here and in TODO.md, with options and a
recommendation); a step that depends on one doesn't start before it is answered.

## Scope

In:

- A new APWorld `apworlds/lockageddon/` (game `Lockageddon`), bundled with the gateway image beside World Locks.
- Its keys take no other game's fillers: per key the Lockageddon slot has a location of its own, which holds an
  ordinary item of the pool. When the key is found, the game server checks that location itself (its console's
  `/send_location`, sent through the gateway): no client runs for the slot. The feed shows it as a line of its own
  kind, not as a cheat.
- Keys are named `Key to {slot}`; a known game may have its own word (`Boat to {slot}` for The Wind Waker), with
  its plural. One key for worlds that open together (a SyncLock): `Keys to {A} and {B}`, or with the games' own
  words `{X}, {Y} and {Z} for {slot names}`.
- Several keys a world: a fixed number or a range picked by chance, for all worlds or per slot.
- A YAML that could roll Lockageddon is refused, and so is a second Lockageddon slot (as World Locks since 0.23.6).
- The new session's form reworked (TODO.md, *The locks in the new session's form*): a checkbox for locks, the mixed
  mode only, the bar of random worlds that start open, its number by chance, the locks' progression balancing and
  accessibility, the SyncLocks, several keys.
- Every new text in English and German (`shared/.../i18n`).

Out:

- World Locks changes nothing: the sessions made with it keep it (their spoiler and logic runs need the very same
  APWorld, `BUNDLED_WORLD_LOCKS`), the tracker still reads it. Only a new session gets Lockageddon.
- No release, version or tag (the owner's).

## How it fits the existing code

What World Locks does today, and where Lockageddon goes into it:

| Part | Today (World Locks) | With Lockageddon |
|---|---|---|
| `apworlds/world_locks/__init__.py` | `World Key N` items (64 at most), no locations; removes one filler of the other worlds per key (`stage_generate_basic`); the lock rule on the locked world's origin region (`stage_pre_fill`); `collect`/`remove` mark the locked world stale; slot data `locks: {key: slot}` | A new world beside it: key items, and one location per key whose access rule is that key, so the pool stays even without taking fillers. Slot data says per key which slots it opens and which location it hands out |
| Gateway, `Archipelago.kt` | `locksYaml` writes `zz-world-locks.yaml` from `GenerateRequest.locked`/`earlyKeys`; keeps `bundledWorldLocks`' hash in the seed's state | Writes a Lockageddon YAML from a richer request (locked, random, SyncLocks, keys per world, balancing, accessibility); keeps Lockageddon's hash under a name of its own |
| Gateway, `ConnectCheck.kt` | Refuses a slot's Connect while `slot_passwords.locked` is set (`SlotLocked`) | Unchanged: the tracker clears `locked` once all of the slot's keys are in |
| Gateway, the console | Cheats send `/send`, `/send_location` | The tracker asks for `/send_location <Lockageddon slot> <its location>` when a key is found |
| `server/.../state/Model.kt`, `SessionState.kt` | `WORLD_LOCKS_GAME`; `lockSlots`, `lockedSlots`, `displayItemName` (`Key to {slot}`), `UNLOCK` events; `unlockedByServer` | Both games known as lock games; a key may open several slots and a slot need several keys; the names with the games' words; a new event type for the handed-out item |
| `server/.../session/PlayerYamls.kt` | Refuses a YAML that could roll World Locks (`game`, `triggers`, `linked_options`) | The same for Lockageddon |
| `server/.../admin/Cheats.kt`, `SessionAdmin.kt` | *Unlock* sends the key to the lock slot (`/send`) | The same for a Lockageddon key; the handed-out location follows as for a found key |
| `gateway/.../UploadedSeeds.kt` | An uploaded seed with a World Locks slot is refused | And with a Lockageddon slot |
| `shared/` | `SessionOptions.earlyKeys`, `openSlots`; `WorldPlan.locked`, `random`; `GenerateRequest`; `EventType.UNLOCK`; texts | New fields for the form (see step 5); a new `EventType`; texts in both languages |
| The old web app's `manage/NewSession.kt` (since 0.25.9 `web/src/lib/manage/new/`) | The locks' drop-down and the mixed mode | The rework; its pure logic (the bar's range, the SyncLocks' numbering) in `shared`'s package `web` |
| `archipelago/logic_run.py`, `demo/simulate.py` | Know World Locks | Know Lockageddon |
| `kotlin.Dockerfile` | Copies all of `apworlds/` into the release's `worlds/` | Brings `apworlds/lockageddon` with no change |

Phase 24 may change what users see, the API and the schema (Phase 23's rule was for the review only); each such
change is named in its step.

## Steps, in order

Each step is one pull request into the phase branch, with its tests; a step ends with `.docs/TODO.md` and
`.docs/DONE.md` brought up to date. The checks the sandbox can run are named; what needs Docker, a browser or a real
Archipelago is said, and is then the owner's (or the demo's) to try.

1. **Done (2026-11-29): it works without a client, see *Step 1: the finding* below.
   `/send_location` against a slot nobody is connected to**, the entry's *to try first*. Read Archipelago 0.6.8's
   `MultiServer.py` (`ServerCommandProcessor._cmd_send_location`, `register_location_checks`) for what it needs
   of the slot (a client? a `ctx.locations` entry?), and write down what it does: does the item go out, is the
   check saved, does a second command for the same location do nothing. Then a probe that proves it: a test in
   `archipelago/tests` that drives the command processor of the pinned release, if the sandbox can install it;
   else a script under `scripts/` for the owner to run against a running session (World Locks has no locations,
   so a world with one is needed: the probe uses an ordinary game's slot nobody is connected to). Nothing of the
   product changes. *Tested:* the finding in this file, the probe's output; if `/send_location` doesn't work
   without a client, the plan stops here and goes back to the user.
2. **The APWorld**, `apworlds/lockageddon/`: options (the locked slots, SyncLocks, keys per world, early keys, and
   Archipelago's own progression balancing and accessibility, which every slot has), the items (keys, their
   filler), one location per key in a region reached by that key, the lock rule after every world's `pre_fill`
   (as World Locks 1.1.0 learned: `stage_pre_fill`), `collect`/`remove` that mark every world a key opens as
   changed, the checks of `generate_early` (one slot of the game, known slots, at least one world open, limits),
   the slot data. Item names in the datapackage can't depend on the seed (Archipelago's tables are the class's),
   so they are numbered; `Key to {slot}` is what the tracker shows (step 4). *Tested:* `archipelago/tests/
   test_lockageddon.py` with stand-ins, as `test_world_locks.py` does (`python -m unittest discover -s
   archipelago/tests`): the checks, the pool stays even, the rules, several keys, SyncLocks. A real generation
   needs Archipelago: the gateway's `GeneratorTest` and the demo, not here.
3. **Done (2026-12-01, with step 4): the gateway generates with it**: the image brings it (`kotlin.Dockerfile` copies all of `apworlds/`), the request carries the new
   settings, the YAML is written (names as JSON strings), the seed's state keeps its hash, an uploaded seed with
   it is refused. World Locks stays for the seeds made with it. *Tested:* `:gateway:test` (the YAML written,
   the hash kept, the refusal). The image: Docker, not here.
4. **Done (2026-12-01, with step 3): the tracker reads it**: both games are lock games; a slot opens once any one of its keys is in (several keys, a
   SyncLock key opening several slots); the names with the games' words and the plural; the YAML refusal;
   *Unlock* in the admin panel. *Tested:* `:server:test`, `:shared:jvmTest` (`SessionStateTest` with a
   Lockageddon room as the World Locks one has, `PlayerYamlsTest`, `TextsTest`).
5. **Done (2026-12-01): the handed-out item**: when a key is found (or given by *Unlock*), the tracker has the gateway send
   `/send_location` for its location once; written down so a restart or a second look doesn't send it again, and
   sent again if the game server was down or restarted before the room showed it checked. The feed's line of its own kind. *Tested:* `:server:test`,
   `:gateway:test` (the command sent once, after a restart not again); in a running session by the demo.
6. **Done (2026-12-01): the form's rework** (the form's entry in TODO.md): the API's new fields in `shared` (`SessionOptions`,
   `WorldPlan`, the request), the form in the old web app (now `web/`), the logic of the bar and the SyncLocks in `shared`'s package
   `web` with its tests. *Tested:* `:shared:jvmTest`, `:server:test`; the page itself in a browser (the web app's
   build isn't in the sandbox's cache: the owner's, or the demo's).
7. **Done (2026-12-01): docs and the demo**: `FEATURES.md`, `OPERATIONS.md`, the demo's simulation with a Lockageddon slot. *Tested:*
   the demo (Docker), not here.

## Step 1: the finding

Done on 2026-11-29, from the source of Archipelago 0.6.8 (the tag the image pins) and a probe that runs it. **The
game server's console `/send_location` works for a slot nobody is connected to; the plan goes on.**

What the code does (`MultiServer.py`, `ServerCommandProcessor._cmd_send_location`, `register_location_checks`):

- The command needs no client. It looks the slot up by name (`ctx.player_names`, fuzzy: `get_intended_text`), takes
  the slot's game from the multidata (`ctx.games[slot]`) and the location by name or by number, and calls
  `register_location_checks(ctx, team, slot, [location])`. Nothing in it reads `ctx.clients`; the only places that
  touch clients are broadcasts (`broadcast_team`, `broadcast`), which with no client sent to nothing.
- **The item goes out.** For a location the slot has and hasn't checked, `send_items_to` appends the item
  (`NetworkItem(item, location, slot, flags)`) to the receiving slot's `received_items`, and `send_new_items` sends it
  to every client of the receiver that is connected. A receiver with no client keeps it queued: a client that
  connects later is sent its whole list (`get_received_items`) at its Connect. The send is also told to the team
  as an `ItemSend` line (`json_format_send_event`), which only connected clients get.
- **The check is saved.** `ctx.location_checks[team, slot]` takes the location and `ctx.save()` marks the save dirty,
  written at the server's next autosave (`_save`: `location_checks` and `received_items` are in it). After a restart
  (`set_save`) the checks and the queue are back.
- **A second command for the same location does nothing.** `new_locations = set(locations) - ctx.location_checks[...]`
  is empty then, so nothing is sent, nothing is changed and the command prints nothing. The same holds after a
  restart that loaded the save.

What it means for the plan (not changes of the product, only what step 5 has to allow for):

- **Send by number, not by name.** A name is fuzzy-matched (`get_intended_text`): a close but wrong name is taken
  (*Close Match*) or refused with a message, and the numbered names (`Key Location 1`, `Key Location 10`) are the
  kind that come close. A number is exact. The player's name is fuzzy-matched too: `Locks` is the slot's whole name,
  so it matches exactly (*Perfect Match*) and stays so as long as no other slot's name is close to it.
- **The command can't be told to have worked.** A number the slot has no location for is dropped without a word
  (`new_locations.intersection_update(slot_locations)`) and the command still returns success, and one that was
  already checked prints nothing either. Whether the item went out is seen in the room's state (the tracker's
  checked locations for the slot), not in the console's answer; this is also what makes sending it again after a
  restart harmless.
- **The console takes the words with shell rules** (`shlex.split`): a name with quotes or backslashes would be
  mangled; numbers and the generated names are not affected.
- **The recipient needs no client either**, and the item reaches it when it connects. Only the `ItemSend` feed line
  is lost to the room when no client is connected to see it: the tracker has to make its own line for the handed-out
  item (step 5), it can't rely on the game server's.
- **A seed is needed that has the location**: the datapackage of the Lockageddon game must name it, so that
  Archipelago's own tables know the location (a game's `location_name_to_id`).

The probe, `archipelago/tests/send_location_probe.py`, builds a multidata of two slots by hand (slot 1 with two
locations that hold Bob's items, slot 2 Bob), loads it into Archipelago's own `Context`, types console lines into
its `ServerCommandProcessor` and checks all of the above: the item queued for its receiver, the check registered, the
save file written and read back by a new server, a second command by name and by number sending nothing, a number the
slot doesn't have dropped silently, a wrong name or player refused with a reason, the receiver's queue as a connecting
client reads it. 20 checks, all ok on 2026-11-29 against the 0.6.8 tag with Python 3.13. `test_send_location.py` runs
it as a test when `AP_HOME` names a release's directory, and skips otherwise: the sandbox has no Archipelago, so it
runs where Archipelago is, the gateway image's `python-tests` stage (`AP_HOME` is set there; **not yet run there**,
the image isn't built in the sandbox). By hand, on a machine with Python and network access:

```
curl -L -o ap.tgz https://github.com/ArchipelagoMW/Archipelago/archive/refs/tags/0.6.8.tar.gz
mkdir ap && tar -xzf ap.tgz -C ap          # then Archipelago's requirements (requirements.txt) into a venv
AP_HOME=$PWD/ap/Archipelago-0.6.8 SKIP_REQUIREMENTS_UPDATE=1 python archipelago/tests/send_location_probe.py
```

(Archipelago's requirements need not all be there: the worlds that can't import are skipped with a logged error.)
The sandbox ran it that way, with the wheels the probe's imports need (colorama, websockets 13.1, PyYAML, jellyfish,
Jinja2, schema, platformdirs, pathspec, orjson, bsdiff4, typing_extensions, certifi) put on `PYTHONPATH`.

What the probe doesn't cover: a running session with the gateway (the gateway writing the line into the game server's
console, its stdin) and a game client connected to the receiver: the owner's, or the demo's, when step 5 is built.

## What the sandbox lacks

Seen on 2026-11-29 (Archipelago's source, which step 1 needed, is reachable from GitHub and its requirements from PyPI
for a probe, though nothing of it is in the sandbox's build cache): a JDK and Gradle with the cache (`:shared:jvmTest :server:test :gateway:test :database:test`),
Python 3.13 (the wrappers' tests with stand-ins) and a headless Chromium (`page-look`) are there. Not there: Docker
(the images, Testcontainers' integration tests, the demo), Archipelago itself (a real generation, MultiServer), the
web app's build (its Kotlin/Wasm dependencies aren't in the cache, so `page-look` has no form to look at), and the
Maven mirror's login (no new dependency).

## Open questions

Answered by the user on 2026-11-30: 1 (a) one location per key; 2 (b) **any one** of a world's keys opens it; 8 (b) the
slot's name is **`Lockageddon`**; 9 (a) early keys kept; 10 per world. Step 2 is built on these (`apworlds/lockageddon/`).
Answered on 2026-12-01 (steps 3 and 4 are built on them): 3 **a fixed table of names per game word** in the APWorld
(`Boat 3` for a key to a The Wind Waker world, else `Lockageddon Key 3`; `KEY_WORDS`, with `KeyNames` in `shared` the
same table); 4 **English everywhere**, like all item names (keys aren't translated: the server builds the name, the API
carries it as a string); 5 only *Boat* and *Boats* for now, more later; 6 **`Key 2 to {slot}`**, the key's own number
and no total, and `Key to {slot}` for a world with one key (a SyncLock's: `Keys 2 to A and B`; mixed games `Key and Boat
for A and B`). 7 **{item} for {player}, handed out for the key to {slot}**, the Lockageddon slot's line (step 5 is built on it). All ten are answered.

The same as in TODO.md's Lockageddon entry, with the recommendation first. Answers go there and here. On 2026-11-29,
when step 1 was done, none of the ten had been answered (TODO.md's entry still has each as `Open:`).

1. **How many items a key hands out.** (a) one location per key, so the pool stays even; (b) a number per key that
   the form sets. Recommended: (a). With several keys a world, each key hands out one.
2. **Several keys a world: what opens it.** (a) all of its keys; (b) any one of them; (c) a number of them.
   Recommended: (a), the simplest to show (*2 of 3 keys*).
3. **The key names in the game clients.** Archipelago's names can't depend on the seed (its tables are the
   class's): the clients' chat says `Lockageddon Key 3`, only Randogeddon's pages say `Key to Alice`. (a) accept
   that; (b) a fixed table of names per game word (`Boat 3`), which still can't name the slot. Recommended: (a).
4. **The names in German.** (a) the key names translated as every text (`Schlüssel zu {slot}`, the games' words
   too); (b) in English everywhere, as the games' item names are. Recommended: (a), the dashboard's rule.
5. **Which games have their own word, and which.** Only The Wind Waker's *Boat* is given. Recommended: a table in
   `shared` that starts with that one; each further word is the user's to give, never guessed.
6. **With several keys a world, the key's name.** (a) `Key 2 to {slot}`; (b) `Key to {slot} (2 of 3)`.
   Recommended: (b).
7. **The feed's new line.** Its words and whose line it is. (a) *{item} for {player}, handed out for the key to
   {slot}*, as the Lockageddon slot's (which it is in Archipelago); (b) counted for the slot that found the key.
   Recommended: (a).
8. **The slot's name.** (a) `Locks`, as World Locks', so the existing refusal of a YAML with that name stays;
   (b) `Lockageddon`. Recommended: (a).
9. **Early keys** (World Locks' option, `SessionOptions.earlyKeys`): (a) kept; (b) dropped from the form.
   Recommended: (a); the form's entry doesn't name it.
10. **Several keys a world, the range picked by chance**: is the number picked once for all worlds or per world?
    Recommended: per world, within the range set for it.
