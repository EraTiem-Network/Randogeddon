"""Lockageddon step 1: does the game server console's /send_location work for a slot nobody is connected to?

This drives Archipelago's own MultiServer (the pinned release's ServerCommandProcessor and Context, with a hand-made
multidata of two slots) and checks, one by one, what .docs/LOCKAGEDDON.md's finding says. It is not a test module
(its name has no test_ prefix): test_send_location.py runs it in a process of its own, because importing MultiServer
loads Archipelago's worlds and a test module's stand-ins for BaseClasses and worlds would collide with it.

Run by hand:  AP_HOME=/path/to/Archipelago-0.6.8 SKIP_REQUIREMENTS_UPDATE=1 python archipelago/tests/send_location_probe.py
(from the release's own directory, with its requirements installed: in the gateway image that is /opt/archipelago/0.6.8).
Prints each check as `ok:` or `FAILED:`, and exits 1 if one failed. Nothing is connected: no client, no socket.
"""
import asyncio
import io
import contextlib
import os
import pickle
import sys
import tempfile
import zlib

AP_HOME = os.environ.get("AP_HOME", "")
# The repository's archipelago/ (serve.py), found before the release's directory becomes the working one
OWN = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if not os.path.isfile(os.path.join(AP_HOME, "MultiServer.py")):
    sys.exit("AP_HOME must be the directory of an Archipelago release (MultiServer.py in it)")
os.chdir(AP_HOME)
sys.path.insert(0, AP_HOME)
os.environ.setdefault("SKIP_REQUIREMENTS_UPDATE", "true")

import MultiServer  # noqa: E402
from MultiServer import Context, ServerCommandProcessor  # noqa: E402
from NetUtils import NetworkItem, NetworkSlot, SlotType  # noqa: E402
from Utils import restricted_loads, version_tuple  # noqa: E402

LOCKS, BOB = 1, 2           # slot ids; slot 1 plays the part of the Lockageddon slot, slot 2 is the receiver
GAME_LOCKS, GAME_BOB = "Probe Game A", "Probe Game B"
KEY_LOCATION = 7001         # a location of the "Locks" slot ...
OTHER_LOCATION = 7002       # ... and another one
ITEM = 9001                 # ... which hold items of Bob's game (an ordinary item of the pool, for Bob)
OTHER_ITEM = 9002

failures = []


def check(condition, what):
    print(("ok: " if condition else "FAILED: ") + what)
    if not condition:
        failures.append(what)


def multidata():
    return {
        "version": tuple(version_tuple),
        "minimum_versions": {"server": (0, 1, 6), "clients": {}},
        "slot_info": {
            LOCKS: NetworkSlot("Locks", GAME_LOCKS, SlotType.player),
            BOB: NetworkSlot("Bob", GAME_BOB, SlotType.player),
        },
        "seed_name": "probe",
        "connect_names": {"Locks": (0, LOCKS), "Bob": (0, BOB)},
        # slot -> location id -> (item id, receiving slot, item flags)
        "locations": {
            LOCKS: {KEY_LOCATION: (ITEM, BOB, 0b001), OTHER_LOCATION: (OTHER_ITEM, BOB, 0b000)},
            BOB: {},
        },
        "slot_data": {LOCKS: {}, BOB: {}},
        "er_hint_data": {},
        "precollected_items": {LOCKS: [], BOB: []},
        "precollected_hints": {LOCKS: [], BOB: []},
        "datapackage": {
            GAME_LOCKS: {
                "item_name_to_id": {}, "item_name_groups": {}, "checksum": "probe-a",
                "location_name_to_id": {"Key Location 1": KEY_LOCATION, "Key Location 2": OTHER_LOCATION},
                "location_name_groups": {},
            },
            GAME_BOB: {
                "item_name_to_id": {"Probe Item": ITEM, "Other Probe Item": OTHER_ITEM}, "item_name_groups": {},
                "checksum": "probe-b", "location_name_to_id": {}, "location_name_groups": {},
            },
        },
    }


def new_context(save_path=None):
    ctx = Context("localhost", 0, "", "", 1, 10, False)
    ctx._load(multidata(), False)
    if save_path:
        ctx.save_filename = save_path
        ctx.saving = True       # as init_save does, minus its autosave thread and exit hook
    return ctx


def console(ctx, line):
    """One line typed into the game server's console (what the gateway writes to its stdin); returns what it printed."""
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        ctx.commandprocessor(line)
    return out.getvalue().strip()


def bobs_items(ctx):
    return list(ctx.received_items.get((0, BOB, True), []))


async def probe(save_path):
    ctx = new_context(save_path)
    check(not ctx.clients[0][LOCKS] and not ctx.clients[0][BOB] and not ctx.endpoints,
          "no client is connected to any slot")

    # 1. the item goes out
    printed = console(ctx, "/send_location Locks Key Location 1")
    check(printed == "", f"the command prints no error for a slot nobody is connected to (printed: {printed!r})")
    check(ctx.location_checks[0, LOCKS] == {KEY_LOCATION}, "the location is registered as checked for the slot")
    check(bobs_items(ctx) == [NetworkItem(ITEM, KEY_LOCATION, LOCKS, 0b001)],
          "the item of the location is queued for its receiver, as found by the Locks slot")

    # 2. the check is saved
    ctx.save()
    check(ctx.save_dirty, "the check marks the save dirty (the server writes it at its next autosave)")
    check(ctx._save(), "the save file is written")
    with open(save_path, "rb") as f:
        saved = restricted_loads(zlib.decompress(f.read()))
    check(saved["location_checks"].get((0, LOCKS)) == {KEY_LOCATION}, "the save file holds the checked location")
    check(NetworkItem(ITEM, KEY_LOCATION, LOCKS, 0b001) in saved["received_items"][(0, BOB, True)],
          "the save file holds the item queued for its receiver")

    # 3. a second command for the same location does nothing
    printed = console(ctx, "/send_location Locks Key Location 1")
    check(printed == "", "the second command prints no error either")
    check(len(bobs_items(ctx)) == 1, "the second command sends the item no second time")
    check(ctx.location_checks[0, LOCKS] == {KEY_LOCATION}, "the second command changes no check")

    # 4. by ID, the same: nothing again; a location not yet checked goes out
    console(ctx, f"/send_location Locks {KEY_LOCATION}")
    check(len(bobs_items(ctx)) == 1, "by ID, the checked location sends nothing a second time")
    console(ctx, f"/send_location Locks {OTHER_LOCATION}")
    check(len(bobs_items(ctx)) == 2 and ctx.location_checks[0, LOCKS] == {KEY_LOCATION, OTHER_LOCATION},
          "by ID, another location of the slot goes out")

    # 5. an ID the slot doesn't have is dropped without a word (the command still reports success)
    before = (list(bobs_items(ctx)), set(ctx.location_checks[0, LOCKS]))
    printed = console(ctx, "/send_location Locks 123456")
    check(printed == "" and (bobs_items(ctx), ctx.location_checks[0, LOCKS]) == before,
          "an ID the slot doesn't have changes nothing and prints nothing: the gateway can't tell it from success")

    # 6. a name that matches nothing closely, or a player that doesn't exist, prints a reason
    printed = console(ctx, "/send_location Locks Zzzz Qqqq")
    check("closely matches" in printed or "Too many" in printed, f"a name matching nothing prints why: {printed!r}")
    printed = console(ctx, "/send_location Nobody Key Location 1")
    check(printed != "", f"an unknown player prints why: {printed!r}")

    # 7. after a restart: the save is loaded into a new server, the command still does nothing for that location
    check(ctx._save(), "the save is written again, with both checks")
    again = new_context()
    again.set_save(restricted_loads(zlib.decompress(open(save_path, "rb").read())))
    check(again.location_checks[0, LOCKS] == {KEY_LOCATION, OTHER_LOCATION}, "after a restart the checks are kept")
    console(again, "/send_location Locks Key Location 1")
    check(len(bobs_items(again)) == 2, "after a restart the command sends nothing a second time")

    # 8. and the receiver, connecting later, is sent what was queued: its items are in the list a Connect reads
    check([i.item for i in MultiServer.get_received_items(again, 0, BOB, True)] == [ITEM, OTHER_ITEM],
          "the receiver's queue, read as a connecting client reads it, holds both items in order")

    # 9. serve.py's /send_locations (the cheats for several locations): both of the slot's locations in one command,
    # by their IDs, on Archipelago's own console
    sys.path.insert(0, OWN)
    import serve
    serve.install_commands()
    several = new_context()
    printed = console(several, f'/send_locations "Locks" {KEY_LOCATION} {OTHER_LOCATION}')
    check(printed == "", f"/send_locations prints nothing when it checks (printed: {printed!r})")
    check(several.location_checks[0, LOCKS] == {KEY_LOCATION, OTHER_LOCATION},
          "/send_locations checks both locations with one command")
    check([i.item for i in bobs_items(several)] == [ITEM, OTHER_ITEM], "/send_locations sends both items to their receiver")
    console(several, f"/send_locations Locks {KEY_LOCATION} 123456")
    check(len(bobs_items(several)) == 2, "/send_locations sends nothing again for a checked location or an ID the slot lacks")
    for line in (f"/send_locations Nobody {KEY_LOCATION}", "/send_locations Locks", "/send_locations Locks Key"):
        fresh = new_context()
        printed = console(fresh, line)
        check(printed != "" and not fresh.location_checks[0, LOCKS], f"{line!r} checks nothing and prints why: {printed!r}")


with tempfile.TemporaryDirectory() as tmp:
    asyncio.run(probe(os.path.join(tmp, "probe.apsave")))

if failures:
    print(f"{len(failures)} check(s) FAILED")
    sys.exit(1)
print("all checks ok")
