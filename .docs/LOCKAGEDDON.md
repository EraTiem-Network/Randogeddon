# Lockageddon

Our APWorld for locks (`apworlds/lockageddon/`, needs Archipelago 0.6.7 or newer): some worlds start locked and open
once a key is found in another world. It is in the gateway's image. World Locks (`apworlds/world_locks/`) is its
predecessor and only serves the sessions made with it.

## Rules

- One slot, `Lockageddon`, holds the keys; a multiworld has at most one. Nobody plays it, and nobody can connect as it
  (`SlotLocked`).
- Each key is a progression item with one location of its own, which only that key opens. That location holds an
  ordinary item of the pool, so no other game gives up a filler. Finding the key hands that item out.
- A world can have several keys; **any one** of them opens it.
- A **SyncLock** is a group of at least two worlds; each of its keys opens all of them.
- At least one world stays open. A key may lie in a world that is itself locked by another key: the seed always stays
  completable.
- At most 128 keys in all and 16 per world or SyncLock.

## Options

The [new session's form](FEATURES.md#creating-a-session) writes the slot's YAML; for a generation by hand:

```yaml
name: Lockageddon
game: Lockageddon
Lockageddon:
  locked_worlds: ["Alice-Celeste"]
  sync_locks: [["Bob-Yacht", "Carol-Ship"]]
  keys_min: 1
  keys_max: 3
  keys_per_slot: {"Alice-Celeste": "2"}
  early_keys: false
  progression_balancing: 50
  accessibility: full
```

| Option | What it is | Default |
|---|---|---|
| `locked_worlds` | Slot names of the worlds that start locked, each with keys of its own | none |
| `sync_locks` | Groups of slot names that open together; a world in one group is in no other list | none |
| `keys_min`, `keys_max` | Keys per world (1 to 16), picked by chance for each world or SyncLock | 1 |
| `keys_per_slot` | One world's own number, `"2"` or a range `"1-3"`; for a SyncLock name one of its worlds | none |
| `early_keys` | Keys lie somewhere reachable from the start | `false` |

`progression_balancing` and `accessibility` are Archipelago's own options. The generation stops with a message on an
unknown slot name, a world locked twice, or when no world stays open.

In Randogeddon the slot comes from the form alone. Refused are a player YAML that could roll Lockageddon or World
Locks (in `game`, `triggers` or `linked_options`), with locks on a slot named `Lockageddon` or `Locks`, and an uploaded
seed with a lock slot.

## Names

Archipelago's item names can't name a slot, so the keys are numbered over the whole seed. A game may have a word of
its own; so far only The Wind Waker does (*Boat*). The table is `KEY_WORDS` in the APWorld and `@words` in the
tracker's `state/key_names.ex`: change both together.

| Where | Key | Of a The Wind Waker world |
|---|---|---|
| Game clients | `Lockageddon Key 3` | `Boat 3` |
| Dashboard | `Key to Alice` | `Boat to Alice` |
| … a world's second of several keys | `Key 2 to Alice` | `Boat 2 to Alice` |
| … a SyncLock | `Keys to A and B` | `Boats to A and B` |

A SyncLock of different games is a `Lockageddon Key` in the clients and `Key and Boat for A and B` on the dashboard.
Key names are English in every language.

## Data

| What | Names | IDs |
|---|---|---|
| Keys | `Lockageddon Key 1` to `128` | 7500000 to 7500127 |
| Filler (not placed) | `Lockageddon Dust` | 7500128 |
| Keys with a word | `Boat 1` to `128` | 7501000 to 7501127; the next word (sorted) 1000 further |
| Locations | `Key Location 1` to `128` | 7600000 to 7600127 |

The key with number *n* hands out `Key Location n`. The slot data says what each key opens:

```json
{"locks": {"Lockageddon Key 1": {"slots": ["Alice-Celeste"], "location": "Key Location 1", "location_id": 7600000}}}
```

The lock is a rule on every location and exit of the locked world's origin region, set in `stage_pre_fill`: after the
other worlds' own `pre_fill`, which knows no keys.

## When a key is found

1. The slots it opens are unlocked at the gateway; their players get password and files.
2. The tracker has the game server run `/send_location "Lockageddon" "<location_id>"`, once per key, and again only if
   the game server started anew without showing the location checked.
3. The item reaches its player. The feed says *{item} for {player}, handed out for the key to {slot}*.

*Unlock* in the panel checks the key's location in the world that holds it (without a spoiler log it gives the key
itself); the rest is the same. If an item doesn't arrive: [running the server](OPERATIONS.md#lockageddon).

## The finding: `/send_location` without a client

Checked against Archipelago 0.6.8's `MultiServer.py`; the handing out relies on it:

- The command works for a slot nobody is connected to: the item goes to its receiver, or waits until they connect.
- The check is saved and survives a restart; a second command for the same location does nothing.
- Send the location's number: names are matched loosely.
- The console's answer doesn't say whether it worked (an unknown number is dropped silently). Only the room's checked
  locations do.
- With no client connected nobody hears the game server's own line, so the tracker writes the feed's.

`archipelago/tests/send_location_probe.py` proves this with a made-up two-slot game. `test_send_location.py` runs it in
the gateway image's build, and is skipped where `AP_HOME` names no release. By hand:

```sh
curl -L -o ap.tgz https://github.com/ArchipelagoMW/Archipelago/archive/refs/tags/0.6.8.tar.gz
mkdir ap && tar -xzf ap.tgz -C ap          # then install its requirements.txt into a venv
AP_HOME=$PWD/ap/Archipelago-0.6.8 SKIP_REQUIREMENTS_UPDATE=1 python archipelago/tests/send_location_probe.py
```
