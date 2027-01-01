import os
import sys
import tempfile
import types
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

import own_worlds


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
