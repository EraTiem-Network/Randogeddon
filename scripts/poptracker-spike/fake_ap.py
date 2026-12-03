# PopTracker spike (2026-12-03): a stand-in Archipelago server (RoomInfo, DataPackage, Connected, ReceivedItems,
# Retrieved, SetReply). Arguments: game, item IDs (comma-separated), checked location IDs, seconds to run, and
# optionally the data storage's values by the start of their key (JSON, e.g. '{"room_": 31}': a Get of such a key is
# answered with it, a SetNotify for one with a SetReply five seconds later, as when the player moves) and the slot data
# (JSON). It says the path it was reached by (a client's address with a path) and what the client sent, a password's
# value never (only whether one came). Needs websockets.
import asyncio, json, sys
import websockets
game = sys.argv[1]; items = [int(x) for x in sys.argv[2].split(",") if x]; checked = [int(x) for x in sys.argv[3].split(",") if x]
values = json.loads(sys.argv[5]) if len(sys.argv) > 5 else {}
slot_data = json.loads(sys.argv[6]) if len(sys.argv) > 6 else {}

def value_for(key):
    return next((value for start, value in values.items() if key.startswith(start)), None)

async def handler(ws, path=None):
    print("FAKE: client connected by", path if path is not None else getattr(getattr(ws, "request", None), "path", "?"), flush=True)
    await ws.send(json.dumps([{"cmd": "RoomInfo", "version": {"major": 0, "minor": 6, "build": 8, "class": "Version"},
        "generator_version": {"major": 0, "minor": 6, "build": 8, "class": "Version"}, "tags": ["AP"], "password": False,
        "permissions": {"release": 2, "collect": 2, "remaining": 2}, "hint_cost": 10, "location_check_points": 1,
        "games": [game], "datapackage_checksums": {}, "seed_name": "spike", "time": 0}]))
    async for raw in ws:
        for m in json.loads(raw):
            shown = {k: v for k, v in m.items() if k != "password"}
            if "password" in m:
                shown["password"] = "given" if m["password"] else "empty"
            print("FAKE <-", m.get("cmd"), json.dumps(shown)[:160], flush=True)
            c = m.get("cmd"); out = []
            if c == "GetDataPackage":
                out.append({"cmd": "DataPackage", "data": {"games": {game: {"item_name_to_id": {f"Item {i}": i for i in items},
                    "location_name_to_id": {f"Loc {i}": i for i in checked}, "checksum": "x"}}}})
            elif c == "Connect":
                out.append({"cmd": "Connected", "team": 0, "slot": 1, "players": [{"team": 0, "slot": 1, "alias": m["name"], "name": m["name"], "class": "NetworkPlayer"}],
                    "missing_locations": [], "checked_locations": checked, "slot_data": slot_data, "hint_points": 0,
                    "slot_info": {"1": {"name": m["name"], "game": game, "type": 1, "group_members": [], "class": "NetworkSlot"}}})
                out.append({"cmd": "ReceivedItems", "index": 0, "items": [{"item": i, "location": -1, "player": 1, "flags": 1, "class": "NetworkItem"} for i in items]})
            elif c == "Get":
                out.append({"cmd": "Retrieved", "keys": {k: value_for(k) for k in m.get("keys", [])}})
            elif c == "SetNotify":
                for k in m.get("keys", []):
                    if value_for(k) is not None:
                        async def later(k=k):
                            await asyncio.sleep(5)
                            print("FAKE -> SetReply", k, flush=True)
                            await ws.send(json.dumps([{"cmd": "SetReply", "key": k, "value": value_for(k), "original_value": None}]))
                        asyncio.ensure_future(later())
            if out: await ws.send(json.dumps(out))
async def main():
    async with websockets.serve(handler, "127.0.0.1", 38281, max_size=None):
        await asyncio.sleep(float(sys.argv[4]))
asyncio.run(main())
