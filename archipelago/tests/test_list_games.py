"""list_games.py without Archipelago: stand-in worlds with what it reads of them (Archipelago 0.6.8's
AutoWorldRegister.world_types, a world's zip_path and location_name_to_id, worlds.failed_world_loads).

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
    """The modules `worlds` and `worlds.AutoWorld`, with two made-up games: one bundled, one from an APWorld."""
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

    auto.AutoWorldRegister = Register
    worlds.AutoWorld = auto
    worlds.failed_world_loads = {"broken": "No module named 'nothing'"}
    return {"worlds": worlds, "worlds.AutoWorld": auto}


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
                {"game": "Meadow Quest", "apworld": None, "module": "worlds.meadow"},
                {"game": "Lantern Run", "apworld": "lantern.apworld", "module": "worlds.lantern"},
            ],
            found["games"],
        )
        self.assertEqual([{"name": "broken", "reason": "No module named 'nothing'"}], found["failed"])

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
