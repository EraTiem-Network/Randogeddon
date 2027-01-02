import json
import os
import subprocess
import sys
import tempfile
import types
import unittest
import zipfile
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import own_worlds

# The image's newest release, or the one AP_HOME names
AP_HOME = os.environ.get("AP_HOME") or str(max(Path("/opt/archipelago").glob("*"), default=""))

# An APWorld's world: says that it ran
WORLD = '''
import os
from BaseClasses import Tutorial
from worlds.AutoWorld import WebWorld, World
{extra}
print("ran " + __name__, flush=True)

class Own(World):
    game = {game}
    item_name_to_id = {{"Thing": 1}}
    location_name_to_id = {{"Place": 1}}
    hint_blacklist = {{"Thing"}}
'''

# What a zygote and its fork do, in one process
FORK = '''
import json, os, sys
sys.path.append(os.getcwd())
sys.path.insert(0, sys.argv[1])
import own_worlds
own_worlds.bundled()
import Utils, worlds
bundled = set(worlds.AutoWorldRegister.world_types)
assert Utils.user_path("custom_worlds") != own_worlds.NOWHERE
own_worlds.add(json.loads(sys.argv[2]))
added = {game: world for game, world in worlds.AutoWorldRegister.world_types.items() if game not in bundled}
print(json.dumps({game: [list(world.world_version), game in worlds.network_data_package["games"]]
                  for game, world in added.items()}))
'''


@unittest.skipUnless(os.path.isfile(os.path.join(AP_HOME, "MultiServer.py")), "no Archipelago here")
class OfASessionTest(unittest.TestCase):
    """Archipelago's own import of its worlds, then the APWorlds of a session's games."""

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = folder.name

    def apworld(self, name, game, manifest=None, extra=""):
        with zipfile.ZipFile(os.path.join(self.folder, name + ".apworld"), "w") as archive:
            archive.writestr(f"{name}/__init__.py", WORLD.format(game=game, extra=extra))
            if manifest:
                manifest = {"compatible_version": 7, "version": 7, **manifest}
                archive.writestr(f"{name}/archipelago.json", json.dumps(manifest))

    def add(self, *games):
        """What ran, and the worlds it added: their version, whether their data is there."""
        here = str(Path(__file__).resolve().parents[1])
        done = subprocess.run([sys.executable, "-c", FORK, here, json.dumps(games)], cwd=AP_HOME, text=True,
                              capture_output=True, env={**os.environ, own_worlds.VARIABLE: self.folder}, timeout=60)
        self.assertEqual(0, done.returncode, done.stderr)
        lines = done.stdout.splitlines()
        return [line[4:] for line in lines if line.startswith("ran ")], json.loads(lines[-1])

    def test_only_the_games_it_plays(self):
        self.apworld("played", "'Played'", {"game": "Played", "world_version": "1.2.3"})
        self.apworld("other", "'Other'", {"game": "Other"})
        self.apworld("nameless", "'Nameless'")
        self.assertEqual((["worlds.played"], {"Played": [[1, 2, 3], True]}), self.add("Played", "Archipelago"))
        self.assertEqual((["worlds.nameless"], {"Nameless": [[0, 0, 0], True]}), self.add("Nameless"))
        self.assertEqual(([], {}), self.add("ChecksFinder"))

    def test_never_another_games(self):
        self.apworld("other", "'Other'", {"game": "Other"})
        self.assertEqual(([], {}), self.add("Gone"))

    def test_the_higher_version_of_two(self):
        self.apworld("first", "'Played'", {"game": "Played", "world_version": "1.9.0"})
        self.apworld("second", "'Played'", {"game": "Played", "world_version": "1.10.0"})
        self.assertEqual((["worlds.second"], {"Played": [[1, 10, 0], True]}), self.add("Played"))

    def test_one_it_imports_and_a_name_put_together(self):
        self.apworld("library", "'Library'", {"game": "Library"})
        self.apworld("manual_a_b", "'_'.join(['Manual', 'A', 'B'])", extra="import worlds.library")
        ran, added = self.add("Manual_A_B")
        self.assertEqual(["worlds.library", "worlds.manual_a_b"], ran)
        self.assertEqual({"Library", "Manual_A_B"}, set(added))

    def test_one_that_is_not_there_or_broken(self):
        Path(self.folder, "broken.apworld").write_text("no zip")
        self.apworld("newer", "'Newer'", {"game": "Newer", "minimum_ap_version": "99.0.0"})
        self.apworld("fails", "'Fails'", {"game": "Fails"}, extra="raise RuntimeError('a bug')")
        self.assertEqual(([], {}), self.add("Newer", "Fails", "Nowhere"))


class OwnWorldsTest(unittest.TestCase):
    def setUp(self):
        self.utils = types.ModuleType("Utils")
        self.utils.user_path = lambda *path: "/".join(("/release", *path))
        modules = mock.patch.dict(sys.modules, {"Utils": self.utils})
        modules.start()
        self.addCleanup(modules.stop)
        sys.modules.pop("worlds", None)

    def use(self, folder):
        with mock.patch.dict(os.environ, {own_worlds.VARIABLE: folder}):
            own_worlds.use()

    def test_the_releases_without_a_folder(self):
        self.use("")
        self.assertEqual("/release/custom_worlds", self.utils.user_path("custom_worlds"))

    def test_its_own_folder_and_nothing_else_moved(self):
        with tempfile.TemporaryDirectory() as folder:
            self.use(folder)
            self.assertEqual(folder, self.utils.user_path("custom_worlds"))
            self.assertEqual("/release", self.utils.user_path())
            self.assertEqual("/release/logs", self.utils.user_path("logs"))

    def test_never_the_newest_ones_instead(self):
        with self.assertRaisesRegex(SystemExit, "no folder"):
            self.use("/nowhere/at/all")
        sys.modules["worlds"] = types.ModuleType("worlds")
        with tempfile.TemporaryDirectory() as folder, self.assertRaisesRegex(SystemExit, "imported already"):
            self.use(folder)


if __name__ == "__main__":
    unittest.main()
