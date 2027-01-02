"""game_guides.py without Archipelago: stand-ins for what it reads of it (Archipelago 0.6.8's Options,
get_file_safe_name, AutoWorldRegister.world_types), two made-up worlds: one with everything, held to
contract/gateway/game_guide.json, one whose own code fails.

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import json
import os
import sys
import tempfile
import types
import unittest
from unittest import mock

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, ".."))
SAMPLE = os.path.join(HERE, "..", "..", "contract", "gateway", "game_guide.json")


def stub_options(register) -> types.ModuleType:
    options = types.ModuleType("Options")

    class Option:
        default = 0

    for name in ("Choice", "Toggle", "Range", "FreeText", "OptionDict", "OptionSet", "OptionList"):
        setattr(options, name, type(name, (Option,), {}))

    def from_any(option, given):
        values = {name: value for value, name in option.name_lookup.items()}
        return types.SimpleNamespace(value=values[given] if isinstance(given, str) else int(given))

    options.Choice.from_any = options.Toggle.from_any = classmethod(from_any)
    options.TextChoice = type("TextChoice", (options.Choice,), {})
    options.get_option_groups = lambda world: world.groups

    def generate_yaml_templates(target):
        for game, world in register.world_types.items():
            os.makedirs(os.path.join(target, "Presets"), exist_ok=True)
            with open(os.path.join(target, f"{game}.yaml"), "w", encoding="utf-8-sig") as f:
                f.write(world.template)
            for name in world.web.options_presets:
                with open(os.path.join(target, "Presets", f"{game} - {name}.yaml"), "w", encoding="utf-8-sig") as f:
                    f.write(f"# {name}\n{world.template}")

    options.generate_yaml_templates = generate_yaml_templates
    return options


def stubs() -> dict:
    auto = types.ModuleType("worlds.AutoWorld")
    utils = types.ModuleType("Utils")
    utils.get_file_safe_name = lambda name: "".join(c for c in name if c not in '<>:"/\\|?*')

    class Register:
        world_types = {}

    auto.AutoWorldRegister = Register
    options = stub_options(Register)

    class Goal(options.Choice):
        """What ends the quest.

            Indented."""
        display_name = "Goal"
        name_lookup = {0: "harvest", 1: "the_storm"}

    class FriendlyBees(options.Toggle):
        default = 1
        name_lookup = {0: "false", 1: "true"}

    class Flowers(options.Range):
        """How many flowers."""
        display_name = "Flowers Needed"
        range_start, range_end, default = 1, 50, 10
        special_range_names = {"few": 5}

    class StartTools(options.OptionSet):
        valid_keys = {"Spade", "Lamp"}
        default = frozenset({"Spade"})

    class Meadow:
        """A quiet quest
        through the meadow."""
        world_version = types.SimpleNamespace(as_simple_string=lambda: "1.2.0")
        groups = {"Game Options": {"goal": Goal, "friendly_bees": FriendlyBees},
                  "Harvest": {"flowers": Flowers, "start_tools": StartTools}}
        template = "game: Meadow Quest\n"
        web = types.SimpleNamespace(
            option_groups=[types.SimpleNamespace(name="Harvest", start_collapsed=True)],
            options_page=True,
            bug_report_page="https://example.org/bugs",
            options_presets={"Short": {"goal": "the_storm", "friendly_bees": False, "flowers": "few",
                                       "start_tools": {"Lamp"}, "gone": 1, "broken": None}},
            game_info_languages=["en", "xx"],
            tutorials=[types.SimpleNamespace(tutorial_name="Setup", description="How to set it up.", language="English",
                                             file_name="setup_en.md", authors=["Alice"])],
        )

    class Broken:
        world_version = None
        hidden = True

        @property
        def groups(self):
            raise RuntimeError("no groups")

        web = types.SimpleNamespace(option_groups=None, options_presets=None)

    Meadow.__module__ = Broken.__module__ = "worlds.meadow"
    Register.world_types = {"Meadow Quest": Meadow, "Broken: Game": Broken}
    return {"Options": options, "Utils": utils, "worlds.AutoWorld": auto, "worlds": types.ModuleType("worlds")}


DOCS = {
    "docs/en_Meadow Quest.md": b"# Meadow Quest\n\nWhat is *random*?\n",
    "docs/setup_en.md": b"# Setup\n\n1. Install it\n",
}


def get_data(_module, path):
    if path not in DOCS:
        raise FileNotFoundError(path)
    return DOCS[path]


class GameGuidesTest(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory()
        self.addCleanup(self.dir.cleanup)
        for patch in (mock.patch.dict(sys.modules, stubs()), mock.patch("pkgutil.get_data", get_data)):
            patch.start()
            self.addCleanup(patch.stop)
        sys.modules.pop("game_guides", None)
        import game_guides
        self.addCleanup(sys.modules.pop, "game_guides", None)
        out = os.path.join(self.dir.name, "out.jsonl")
        with mock.patch.object(sys, "argv", ["game_guides.py", out]), self.assertLogs(level="WARNING"):
            game_guides.main()
        with open(out, encoding="utf-8") as f:
            self.found = {guide["game"]: guide for guide in map(json.loads, f)}
        self.game_guides = game_guides

    def test_a_game_is_the_sample(self):
        with open(SAMPLE, encoding="utf-8") as f:
            sample = json.load(f)
        # What the gateway adds or takes out
        for key in ("release", "source", "apworld", "needsFile"):
            del sample[key]
        self.assertEqual({**sample, "hidden": False}, self.found["Meadow Quest"])

    def test_a_world_that_fails_keeps_its_place(self):
        broken = self.found["Broken: Game"]
        self.assertTrue(broken["hidden"])
        self.assertEqual(([], [], "", ""), (broken["groups"], broken["guides"], broken["template"], broken["version"]))

    def test_only_files_of_the_docs_folder(self):
        world = types.SimpleNamespace(__module__="worlds.meadow")
        for name in ("../secret.md", "a/b.md", "a\\b.md", ""):
            self.assertEqual("", self.game_guides.doc(world, name))


if __name__ == "__main__":
    unittest.main()
