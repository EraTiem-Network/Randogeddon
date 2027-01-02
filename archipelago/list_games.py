"""Write the games this Archipelago release loads to JSON, so the gateway knows what it can generate.

Usage: python list_games.py <out.json>
       python list_games.py <out.json> --locations <game>
Loads the worlds as Generate.py does (bundled ones and the apworlds in custom_worlds/), and lists the ones that
failed with Archipelago's reason; a game that can't be generated here for want of a file (its ROM) has its name. With --locations, instead one game's locations (each name with its ID), for the
tracker packs' maps: {"locations": {name: id}}, or {"error": why} for a game it doesn't have.
"""
import json
import os
import sys

import worlds
from BaseClasses import MultiWorld
from worlds.AutoWorld import AutoWorldRegister

# Archipelago writes its settings (host.yaml) again as it ends: not from here
if "settings" in sys.modules:
    sys.modules["settings"].skip_autosave = True


def needed_file(name: str, world) -> str | None:
    """The file (a ROM) without which Archipelago doesn't start to generate the game, where it isn't here.

    Most worlds that name one in their settings generate without it: only the world's own check says.
    """
    # Depends on (Archipelago 0.6.8): a world's stage_assert_generate(multiworld), called before anything is generated;
    # settings' FilePath raising FileNotFoundError("<file> does not exist, but <setting> is required")
    check = getattr(world, "stage_assert_generate", None)
    if check is None:
        return None
    multiworld = MultiWorld(1)
    multiworld.game[1] = name
    try:
        check(multiworld)
    except FileNotFoundError as error:
        file = os.path.basename(str(error.filename)) if error.filename else str(error).split(" does not exist", 1)[0]
        return file.strip()[:200] or "ROM"
    except (Exception, SystemExit):
        # About the slots' options, or a world that asks for more of them: nothing a file would help with
        pass
    return None


def games() -> dict:
    # Depends on (Archipelago 0.6.8): importing worlds loading every world (bundled ones and custom_worlds/);
    # AutoWorldRegister.world_types (game -> world class), a world's zip_path (set for an .apworld), and
    # worlds.failed_world_loads mapping a failed world's name to its reason (0.6.7: the names alone)
    listed = []
    for name, world in AutoWorldRegister.world_types.items():
        zip_path = getattr(world, "zip_path", None)
        listed.append({
            "game": name,
            "apworld": os.path.basename(str(zip_path)) if zip_path else None,
            "module": world.__module__,
            "needsFile": needed_file(name, world),
        })
    loads = worlds.failed_world_loads
    reasons = loads if isinstance(loads, dict) else dict.fromkeys(loads, "see the gateway's log")
    failed = [{"name": name, "reason": str(reason)} for name, reason in reasons.items()]
    return {"games": listed, "failed": failed}


def locations(game: str) -> dict:
    # Depends on (Archipelago 0.6.8): a world class's location_name_to_id (every location with an ID; events have none)
    world = AutoWorldRegister.world_types.get(game)
    if world is None:
        return {"error": f"Archipelago has no world for {game}"}
    return {"locations": {str(name): int(code) for name, code in world.location_name_to_id.items() if code is not None}}


def main() -> None:
    if len(sys.argv) >= 4 and sys.argv[2] == "--locations":
        answer = locations(sys.argv[3])
    else:
        answer = games()
    with open(sys.argv[1], "w", encoding="utf-8") as f:
        json.dump(answer, f, indent=2)


if __name__ == "__main__":
    main()
