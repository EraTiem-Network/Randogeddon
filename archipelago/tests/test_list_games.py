"""list_games.py without Archipelago: stand-in worlds with what it reads of them (Archipelago 0.6.8's
AutoWorldRegister.world_types, a world's zip_path, location_name_to_id and stage_assert_generate,
worlds.failed_world_loads, BaseClasses.MultiWorld).

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import json
import os
import sys
import tempfile
import types
import unittest
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))


def stub_worlds() -> dict:
    """The modules `worlds`, `worlds.AutoWorld` and `BaseClasses`, with two made-up games: one bundled, one from an APWorld."""
    worlds = types.ModuleType("worlds")
    auto = types.ModuleType("worlds.AutoWorld")

    class Meadow:
        __module__ = "worlds.meadow"
        location_name_to_id = {"Old Well": 7001, "Hollow Oak - Chest": 7002, "Victory": None}

    class Lantern:
        __module__ = "worlds.lantern"
        zip_path = "/opt/archipelago/0.6.8/custom_worlds/lantern.apworld"
        location_name_to_id = {"Lamp Room": 1}

    class Register:
        world_types = {"Meadow Quest": Meadow, "Lantern Run": Lantern}

    class MultiWorld:
        def __init__(self, players: int):
            self.game = dict.fromkeys(range(1, players + 1), "Archipelago")

    base = types.ModuleType("BaseClasses")
    base.MultiWorld = MultiWorld
    auto.AutoWorldRegister = Register
    worlds.AutoWorld = auto
    worlds.failed_world_loads = {"broken": "No module named 'nothing'"}
    return {"worlds": worlds, "worlds.AutoWorld": auto, "BaseClasses": base}


class ListGamesTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        patch = mock.patch.dict(sys.modules, stub_worlds())
        patch.start()
        self.addCleanup(patch.stop)
        sys.modules.pop("list_games", None)
        import list_games
        self.list_games = list_games
        self.out = os.path.join(self.dir.name, "out.json")

    def run_with(self, *args) -> dict:
        with mock.patch.object(sys, "argv", ["list_games.py", self.out, *args]):
            self.list_games.main()
        with open(self.out, encoding="utf-8") as f:
            return json.load(f)

    def test_the_games_and_the_worlds_that_failed(self):
        found = self.run_with()
        self.assertEqual(
            [
                {"game": "Meadow Quest", "apworld": None, "module": "worlds.meadow", "needsFile": None},
                {"game": "Lantern Run", "apworld": "lantern.apworld", "module": "worlds.lantern", "needsFile": None},
            ],
            found["games"],
        )
        self.assertEqual([{"name": "broken", "reason": "No module named 'nothing'"}], found["failed"])

    def test_the_file_a_game_cant_be_generated_without(self):
        meadow = sys.modules["worlds.AutoWorld"].AutoWorldRegister.world_types["Meadow Quest"]
        asked = []

        def checked_with(error):
            def check(multiworld):
                asked.append(multiworld.game)
                if error:
                    raise error
            meadow.stage_assert_generate = check
            return self.run_with()["games"][0]["needsFile"]

        missing = "Meadow (USA) does not exist, but MeadowSettings.rom_file is required"
        self.assertEqual("Meadow (USA)", checked_with(FileNotFoundError(missing)))
        self.assertEqual("meadow.sfc", checked_with(FileNotFoundError(2, "No such file", "/opt/roms/meadow.sfc")))
        self.assertEqual("ROM", checked_with(FileNotFoundError()))
        # Passed, and what no file would help with
        self.assertIsNone(checked_with(None))
        self.assertIsNone(checked_with(AssertionError("no key items")))
        self.assertIsNone(checked_with(SystemExit(1)))
        self.assertEqual({1: "Meadow Quest"}, asked[0])

    def test_an_older_release_names_the_failed_worlds_alone(self):
        sys.modules["worlds"].failed_world_loads = ["broken"]
        self.assertEqual(["broken"], [one["name"] for one in self.run_with()["failed"]])

    def test_one_games_locations_with_their_ids(self):
        found = self.run_with("--locations", "Meadow Quest")
        # An event (no ID) isn't a location a client checks
        self.assertEqual({"locations": {"Old Well": 7001, "Hollow Oak - Chest": 7002}}, found)

    def test_a_game_it_doesnt_have(self):
        found = self.run_with("--locations", "Nowhere")
        self.assertIn("error", found)
        self.assertNotIn("locations", found)


if __name__ == "__main__":
    unittest.main()
