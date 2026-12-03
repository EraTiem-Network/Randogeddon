# PopTracker spike (2026-12-03): a stand-in Archipelago server (RoomInfo, DataPackage, Connected, ReceivedItems,
# Retrieved). Arguments: game, item IDs (comma-separated), checked location IDs, seconds to run. Needs websockets.
import asyncio, json, re, sys
import websockets
game = sys.argv[1]; items = [int(x) for x in sys.argv[2].split(",") if x]; checked = [int(x) for x in sys.argv[3].split(",") if x]
async def handler(ws):
    print("FAKE: client connected", flush=True)
    await ws.send(json.dumps([{"cmd": "RoomInfo", "version": {"major": 0, "minor": 6, "build": 8, "class": "Version"},
        "generator_version": {"major": 0, "minor": 6, "build": 8, "class": "Version"}, "tags": ["AP"], "password": False,
        "permissions": {"release": 2, "collect": 2, "remaining": 2}, "hint_cost": 10, "location_check_points": 1,
        "games": [game], "datapackage_checksums": {}, "seed_name": "spike", "time": 0}]))
    async for raw in ws:
        for m in json.loads(raw):
            print("FAKE <-", m.get("cmd"), json.dumps(m)[:160], flush=True)
            c = m.get("cmd"); out = []
            if c == "GetDataPackage":
                out.append({"cmd": "DataPackage", "data": {"games": {game: {"item_name_to_id": {f"Item {i}": i for i in items},
                    "location_name_to_id": {f"Loc {i}": i for i in checked}, "checksum": "x"}}}})
            elif c == "Connect":
                out.append({"cmd": "Connected", "team": 0, "slot": 1, "players": [{"team": 0, "slot": 1, "alias": m["name"], "name": m["name"], "class": "NetworkPlayer"}],
                    "missing_locations": [], "checked_locations": checked, "slot_data": {}, "hint_points": 0,
                    "slot_info": {"1": {"name": m["name"], "game": game, "type": 1, "group_members": [], "class": "NetworkSlot"}}})
                out.append({"cmd": "ReceivedItems", "index": 0, "items": [{"item": i, "location": -1, "player": 1, "flags": 1, "class": "NetworkItem"} for i in items]})
            elif c == "Get":
                out.append({"cmd": "Retrieved", "keys": {k: None for k in m.get("keys", [])}})
            if out: await ws.send(json.dumps(out))
async def main():
    async with websockets.serve(handler, "127.0.0.1", 38281, max_size=None):
        await asyncio.sleep(float(sys.argv[4]))
asyncio.run(main())
