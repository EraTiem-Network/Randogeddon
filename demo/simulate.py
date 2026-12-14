"""Plays a demo session (demo/a or demo/b) against a running server, so the dashboard has something to show.

Fake game clients connect to every world that is open, check locations (quickly at first, then slowly, so the
dashboard keeps moving), chat a little, finish one world and find the keys of the locked worlds on a schedule:
the first two keys are found after a while, the third one late (it is hinted first). Every world reaches its goal
within about DEMO_MINUTES (default 15); then the script exits, which `scripts/demo.sh loop` takes as the end of a
round.

Locked worlds are only played once their key has been found, just like the real session; one whose key isn't found
within DEMO_MINUTES is said and left. Nobody connects as the locks' slot (the gateway refuses it), this script
neither: it watches as a tracker on a world that is open and reads the locks' slot's slot data from there.

Run inside the gateway image (it has Archipelago and aiohttp), with the session's slot passwords
(`randogeddon slots --json <session>`) and its world that finishes early (DEMO_FINISHER):
    docker run --rm --network randogeddon_default -v $PWD/demo:/demo:ro -v $PWD/output/demo:/slots:ro \
        -e DEMO_FINISHER=Team-RoR2 --entrypoint python randogeddon-gateway:0.6.8 /demo/simulate.py \
        ws://gateway:38281/<session> /slots/<session>.json
"""
import asyncio
import json
import os
import random
import sys

import aiohttp

URL = sys.argv[1] if len(sys.argv) > 1 else "ws://localhost:38281"
# Slot name -> password, from `randogeddon slots --json`
PASSWORDS = json.load(open(sys.argv[2]))["slots"] if len(sys.argv) > 2 else {}
# The locks' slot: Lockageddon's for a new session, World Locks' `Locks` for one made before it (never connected as)
LOCK_SLOTS = ("Lockageddon", "Locks")
LOCK_GAMES = ("Lockageddon", "World Locks")
# When each key (sorted by key name) may be picked up, in seconds after start; None = only hinted. The last one is
# found late, so a world stays locked for a while (and its key is hinted first), but every world can finish.
KEY_SCHEDULE = [25, 75, 180]
LATE_KEY = 120           # keys due later than this are hinted at HINT_AFTER
HINT_AFTER = 40
# The whole demo takes about this long: every world spreads its remaining checks evenly up to the end
END = float(os.environ.get("DEMO_MINUTES", "15")) * 60
FAST_PHASE = 30          # seconds of quick checks at the start
FAST_SHARE = 0.3         # share of a world's locations checked in the fast phase
BREAKS = {"Bob-Timespinner": (100, 40)}  # world -> (leave after s, come back after s), for the connection log
# A world whose key was just found may still be refused as locked for a moment (the server writes the unlock a
# moment after this script hears of the key): its Connect is tried again this often, this many seconds apart
LOCKED_TRIES = 8
LOCKED_PAUSE = 2
CHAT = ["gl hf everyone!", "who has my dash?", "that was a long dungeon", "BK for a bit, brb", "nice send!",
        "this seed is spicy", "hint me senpai", "found something shiny"]

random.seed(4)
loop = asyncio.get_event_loop
start = 0.0
unlocked: set[str] = set()      # slot names whose key has been found
key_of: dict[str, set[str]] = {}  # locked slot -> the names of its keys (any one opens it; a SyncLock's key several slots)
key_items: dict[int, str] = {}    # the lock game's key item id -> key name
lock_game = LOCK_GAMES[0]


def elapsed() -> float:
    return loop().time() - start


class Refused(Exception):
    """The server refused a Connect (ConnectionRefused), with its errors."""

    def __init__(self, name: str, packet: dict):
        super().__init__(f"{name}: {packet}")
        self.errors = packet.get("errors", [])


async def session(name: str, game: str, tags=("AP",)):
    """Connects one client (see connect). A world believed unlocked that is refused as locked is tried again a few
    times (the server hears of its key a moment after this script); every other refusal ends the script."""
    for attempt in range(1, LOCKED_TRIES + 1):
        try:
            return await connect(name, game, tags)
        except Refused as refused:
            if "SlotLocked" not in refused.errors or name not in unlocked:
                raise SystemExit(str(refused))
            if attempt == LOCKED_TRIES:
                raise SystemExit(f"{refused} (still locked {LOCKED_TRIES * LOCKED_PAUSE} s after its key was found)")
            print(f"{name}: refused as locked just after its key was found, trying again in {LOCKED_PAUSE} s",
                  flush=True)
            await asyncio.sleep(LOCKED_PAUSE)


async def connect(name: str, game: str, tags):
    """Connects one client. A background task keeps reading, which also answers the server's keep-alive pings."""
    http = aiohttp.ClientSession()
    ws = await http.ws_connect(URL, max_msg_size=0, compress=15, heartbeat=20)
    queue: asyncio.Queue = asyncio.Queue()

    async def reader():
        async for msg in ws:
            if msg.type == aiohttp.WSMsgType.TEXT:
                for packet in json.loads(msg.data):
                    queue.put_nowait(packet)
        queue.put_nowait({"cmd": "_closed"})

    asyncio.create_task(reader())

    async def recv(cmd=None):
        while True:
            packet = await queue.get()
            if packet["cmd"] == "_closed":
                raise ConnectionError(f"{name}: connection closed")
            if packet["cmd"] == "ConnectionRefused":
                raise Refused(name, packet)
            if cmd is None or packet["cmd"] == cmd:
                return packet

    try:
        room = await recv("RoomInfo")
        await ws.send_json([{"cmd": "Connect", "password": PASSWORDS.get(name, ""), "game": game, "name": name,
                             "uuid": f"demo-{name}", "version": room["version"], "items_handling": 0b111,
                             "tags": list(tags), "slot_data": True}])
        connected = await recv("Connected")
    except Refused:
        await ws.close()
        await http.close()
        raise
    return http, ws, recv, connected


def read_locks(slot_data: dict):
    """The slot data's locks: World Locks' `{key: slot}`, Lockageddon's `{key: {"slots": [...], ...}}`."""
    for key, opened in slot_data["locks"].items():
        for world in [opened] if isinstance(opened, str) else opened["slots"]:
            key_of.setdefault(world, set()).add(key)


def found_key(item: int):
    """A key item of the lock game turned up: the worlds it opens (any one key opens its world)."""
    key = key_items.get(item)
    for world, keys in key_of.items():
        if key in keys:
            unlocked.add(world)


async def learn_locks(ws, recv):
    """Which keys open which world (the locks' slot's slot data, read with a Get), and the key items' ids."""
    slot_data = f"_read_slot_data_{lock_player}"
    await ws.send_json([{"cmd": "Get", "keys": [slot_data]}])
    read_locks((await recv("Retrieved"))["keys"][slot_data])
    every_key = set().union(*key_of.values())
    await ws.send_json([{"cmd": "GetDataPackage", "games": [lock_game]}])
    items = (await recv("DataPackage"))["data"]["games"][lock_game]["item_name_to_id"]
    key_items.update({v: k for k, v in items.items() if k in every_key})


async def watch_keys(recv):
    """Sees keys arrive: each item sent to the locks' slot is told to every client (an ItemSend), this one too."""
    while True:
        packet = await recv("PrintJSON")
        if packet.get("type") in ("ItemSend", "ItemCheat") and packet.get("receiving") == lock_player:
            found_key(packet["item"]["item"])


async def play(name: str, game: str, finisher: bool):
    while name in key_of and name not in unlocked:
        # A key that never comes (its location not reached): said, instead of waiting for ever
        if elapsed() > END:
            print(f"{name}: its key wasn't found within {END / 60:.0f} minutes: not played", flush=True)
            return
        await asyncio.sleep(1)
    http, ws, recv, connected = await session(name, game)
    missing = list(connected["missing_locations"])
    random.shuffle(missing)
    await ws.send_json([{"cmd": "StatusUpdate", "status": 20}])

    # Which of my locations hold keys? Scouting doesn't reveal anything to the players, only to this script.
    await ws.send_json([{"cmd": "LocationScouts", "locations": missing, "create_as_hint": 0}])
    scouted = (await recv("LocationInfo"))["locations"]
    my_keys = {}
    key_at = {}  # location -> the key item it holds
    for info in scouted:
        if info["player"] == lock_player and info["item"] in key_items:
            index = int(key_items[info["item"]].rsplit(" ", 1)[1]) - 1  # "World Key 3", "Boat 3" -> 2
            my_keys[info["location"]] = KEY_SCHEDULE[index] if index < len(KEY_SCHEDULE) else None
            key_at[info["location"]] = info["item"]
    hinted = False

    total = len(connected["checked_locations"]) + len(missing)
    fast = int(total * FAST_SHARE)
    checked = 0
    took_break = False
    while missing:
        now = elapsed()
        if name in BREAKS and not took_break and now >= BREAKS[name][0]:
            took_break = True
            await ws.send_json([{"cmd": "Say", "text": "dinner, back in a bit"}])
            await ws.close()
            await http.close()
            await asyncio.sleep(BREAKS[name][1])
            http, ws, recv, connected = await session(name, game)
            await ws.send_json([{"cmd": "StatusUpdate", "status": 20}, {"cmd": "Say", "text": "back!"}])
            continue
        # A key location only once its time has come
        candidates = [loc for loc in missing if loc not in my_keys or (my_keys[loc] is not None and now >= my_keys[loc])]
        due = [loc for loc in candidates if loc in my_keys]
        if not hinted and now >= HINT_AFTER:
            hinted = True
            # A few ordinary hints too, like a shop or a hint statue would create (automatic hints)
            extra = [loc for loc in missing if loc not in my_keys][:2]
            if extra:
                await ws.send_json([{"cmd": "LocationScouts", "locations": extra, "create_as_hint": 2}])
            for loc, when in my_keys.items():
                if when is None or when > LATE_KEY:
                    await ws.send_json([{"cmd": "LocationScouts", "locations": [loc], "create_as_hint": 2}])
        if not candidates:
            await asyncio.sleep(2)
            continue
        location = due[0] if due else candidates[0]
        missing.remove(location)
        checked += 1
        await ws.send_json([{"cmd": "LocationChecks", "locations": [location]}])
        if location in key_at:
            # Found here: its worlds open (the ItemSend says so too, and of keys found elsewhere)
            found_key(key_at[location])
        if random.random() < 0.04:
            await ws.send_json([{"cmd": "Say", "text": random.choice(CHAT)}])
        if now < FAST_PHASE and checked < fast:
            await asyncio.sleep(random.uniform(0.2, 0.6))
        elif missing:
            # Evenly up to this world's end (the finisher is done halfway), a little irregular
            end = END * (0.5 if finisher else 1.0)
            pause = max(0.3, (end - elapsed()) / len(missing))
            await asyncio.sleep(pause * random.uniform(0.6, 1.4))
    await ws.send_json([{"cmd": "StatusUpdate", "status": 30}])
    await ws.send_json([{"cmd": "Say", "text": "done! GG"}])
    print(f"{name} done after {elapsed():.0f} s", flush=True)
    # Stays connected (online on the dashboard) until every world is done


async def main():
    global start, lock_player
    start = loop().time()
    global lock_game
    # The world that finishes during the demo: a small one that starts open
    finisher = os.environ.get("DEMO_FINISHER", "Team-RoR2")
    # Learn the slots from the Connected packet of a world that is open, as a tracker: the finisher first, else the
    # first one not refused as locked (never the locks' slot, which the gateway refuses). The game server may still be
    # starting (the gateway closes the connection until it listens), the gateway may not have read the locks yet (every
    # world locked until then): try again for a minute
    candidates = sorted((n for n in PASSWORDS if n not in LOCK_SLOTS), key=lambda n: n != finisher)
    connected = None
    for attempt in range(30):
        try:
            for name in candidates:
                try:
                    # connect(), not session(): a world refused as locked is the answer here, the next one is tried
                    http, ws, recv, connected = await connect(name, "", ("Tracker",))
                    break
                except Refused as refused:
                    if "SlotLocked" not in refused.errors:
                        raise SystemExit(str(refused))
            if connected:
                break
            if attempt == 29:
                raise SystemExit("Every world is refused as locked")
        except (ConnectionError, aiohttp.ClientError):
            if attempt == 29:
                raise
        await asyncio.sleep(2)
    start = loop().time()
    slots = {int(s): info for s, info in connected["slot_info"].items()}
    lock_player = next(s for s, info in slots.items() if info["game"] in LOCK_GAMES)
    lock_game = slots[lock_player]["game"]

    # The locks, then keys as they arrive, on that connection (it stays, as a tracker it isn't online on the dashboard)
    await learn_locks(ws, recv)
    asyncio.create_task(watch_keys(recv))

    worlds = [(info["name"], info["game"]) for s, info in sorted(slots.items()) if info["game"] not in LOCK_GAMES]
    tasks = [asyncio.create_task(play(name, game, name == finisher)) for name, game in worlds]
    print(f"Playing {len(worlds)} worlds in about {END / 60:.0f} minutes; locked: {', '.join(key_of)}", flush=True)
    await asyncio.gather(*tasks)
    # Every world is at its goal: the session is at 100 %. The exit tells scripts/demo.sh loop to start a new round.
    print(f"All worlds done after {elapsed():.0f} s", flush=True)


lock_player = 0
asyncio.run(main())
