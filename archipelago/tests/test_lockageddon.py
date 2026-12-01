"""The Lockageddon APWorld (apworlds/lockageddon/) without Archipelago: stand-ins for the few classes it imports.

A real generation needs Archipelago (the gateway's GeneratorTest, the demo). Run from the repository:
python -m unittest discover -s archipelago/tests
"""
import enum
import importlib.util
import os
import sys
import types
import unittest
from types import SimpleNamespace
from unittest import mock

WORLD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "apworlds", "lockageddon", "__init__.py")
RULES = []  # (spot, rule) as add_rule got them


class ItemClassification(enum.IntFlag):
    filler = 0
    progression = 1


class Item:
    game = "Celeste 64"

    def __init__(self, name, classification, code, player):
        self.name, self.classification, self.code, self.player = name, classification, code, player


class Location:
    def __init__(self, player, name, address, parent):
        self.player, self.name, self.address, self.parent_region = player, name, address, parent
        self.access_rule = None


class Region:
    def __init__(self, name, player, multiworld):
        self.name, self.player = name, player
        self.locations, self.exits = [], []

    def connect(self, other, name, rule=None):
        self.exits.append(SimpleNamespace(name=name, target=other, rule=rule))


class OptionError(ValueError):
    pass


class World:
    def __init__(self, multiworld, player):
        self.multiworld = multiworld
        self.player = player
        self.random = multiworld.random
        self.origin_region_name = "Menu"

    @property
    def player_name(self):
        return self.multiworld.player_name[self.player]

    def collect(self, state, item):
        return True

    def remove(self, state, item):
        return True


def stubs() -> dict:
    base = types.ModuleType("BaseClasses")
    base.CollectionState = object
    base.Item, base.Location, base.Region = Item, Location, Region
    base.ItemClassification = ItemClassification
    base.MultiWorld = object
    base.Tutorial = lambda *args: SimpleNamespace(args=args)
    options = types.ModuleType("Options")
    options.OptionError = OptionError
    for name in ("OptionSet", "OptionList", "OptionDict", "Range", "Toggle", "PerGameCommonOptions"):
        setattr(options, name, type(name, (), {}))
    worlds = types.ModuleType("worlds")
    auto = types.ModuleType("worlds.AutoWorld")
    auto.WebWorld = type("WebWorld", (), {})
    auto.World = World
    generic = types.ModuleType("worlds.generic")
    rules = types.ModuleType("worlds.generic.Rules")
    rules.add_rule = lambda spot, rule: RULES.append((spot, rule))
    return {"BaseClasses": base, "Options": options, "worlds": worlds, "worlds.AutoWorld": auto,
            "worlds.generic": generic, "worlds.generic.Rules": rules}


def load():
    with mock.patch.dict(sys.modules, stubs()):
        spec = importlib.util.spec_from_file_location("lockageddon_under_test", WORLD)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    return module


lockageddon = load()
GAME = lockageddon.GAME
Lockageddon = lockageddon.LockageddonWorld


class State:
    """A collection state that has the items it is given."""

    def __init__(self, items=()):
        self.items = set(items)
        self.stale, self.reachable_regions, self.blocked_connections = {}, {}, {}

    def has(self, item, player):
        return (item, player) in self.items

    def has_any(self, items, player):
        return any(self.has(item, player) for item in items)


class MultiWorld:
    def __init__(self, games: dict, pick=lambda low, high: low):
        """[games]: slot name -> game, numbered from 1. [pick]: what random.randint gives."""
        self.player_ids = tuple(range(1, len(games) + 1))
        self.player_name = dict(zip(self.player_ids, games))
        self.worlds = {p: SimpleNamespace(game=game, origin_region_name="Menu") for p, game in
                       zip(self.player_ids, games.values())}
        self.itempool = []
        self.early_items = {p: {} for p in self.player_ids}
        self.regions = []
        self.random = SimpleNamespace(randint=pick)
        self.completion_condition = {}

    def get_game_players(self, game):
        return tuple(p for p in self.player_ids if self.worlds[p].game == game)

    def get_game_worlds(self, game):
        return [w for w in self.worlds.values() if w.game == game]

    def get_region(self, name, player):
        return self.worlds[player].region


def make(multiworld, player, locked=(), sync=(), least=1, most=1, per_slot=None, early=0):
    world = Lockageddon(multiworld, player)
    value = lambda v: SimpleNamespace(value=v)
    world.options = SimpleNamespace(locked_worlds=value(set(locked)), sync_locks=value([list(g) for g in sync]),
                                    keys_min=value(least), keys_max=value(most),
                                    keys_per_slot=value(per_slot or {}), early_keys=value(early))
    multiworld.worlds[player] = world
    return world


GAMES = {"Alice-Celeste": "Celeste 64", "Bob-Yacht": "Yacht Dice", "Carol-Ship": "Wind Waker", "Lockageddon": GAME,
         "Dave-Open": "Hollow Knight"}


class GenerateEarlyTest(unittest.TestCase):
    def refused(self, multiworld, world, text):
        with self.assertRaises(OptionError) as refused:
            world.generate_early()
        self.assertIn(text, str(refused.exception))

    def test_one_key_a_locked_world(self):
        multiworld = MultiWorld(GAMES)
        world = make(multiworld, 4, ["Alice-Celeste", "Bob-Yacht"])
        world.generate_early()
        self.assertEqual({"Lockageddon Key 1": [("Alice-Celeste", 1)], "Lockageddon Key 2": [("Bob-Yacht", 2)]},
                         world.locks)
        self.assertEqual({"Lockageddon Key 1": "Key Location 1", "Lockageddon Key 2": "Key Location 2"},
                         world.key_locations)

    def test_a_game_with_its_own_word_names_its_keys(self):
        games = {"Alice-Celeste": "Celeste 64", "Zelda-Wind": "The Wind Waker", "Link-Wind": "The Wind Waker",
                 "Lockageddon": GAME, "Dave-Open": "Hollow Knight",
                 "Erin-Open": "Yacht Dice"}
        multiworld = MultiWorld(games)
        world = make(multiworld, 4, ["Alice-Celeste", "Zelda-Wind"], sync=[["Link-Wind", "Dave-Open"]])
        world.generate_early()
        # One word for the games of a key's worlds, else the generic name; the number is the key's place among all keys; a SyncLock of mixed games gets the generic name
        self.assertEqual(["Lockageddon Key 1", "Lockageddon Key 2", "Boat 3"], list(world.locks))
        self.assertTrue(all(name in Lockageddon.item_name_to_id for name in world.locks))
        self.assertEqual("Key Location 3", world.key_locations["Boat 3"])
        self.assertEqual(["Boat 3"], world.keys_of[2])

    def test_every_world_locked(self):
        multiworld = MultiWorld({"Alice-Celeste": "Celeste 64", "Lockageddon": GAME})
        self.refused(multiworld, make(multiworld, 2, ["Alice-Celeste"]), "at least one world must stay open")

    def test_a_second_lockageddon_slot(self):
        multiworld = MultiWorld({**GAMES, "Second": GAME})
        make(multiworld, 5)
        self.refused(multiworld, make(multiworld, 4), "only one Lockageddon slot")

    def test_unknown_slot(self):
        multiworld = MultiWorld(GAMES)
        self.refused(multiworld, make(multiworld, 4, ["Nobody"]), "unknown slots: Nobody")

    def test_the_lockageddon_slot_itself(self):
        multiworld = MultiWorld(GAMES)
        self.refused(multiworld, make(multiworld, 4, ["Lockageddon"]), "can't be locked itself")

    def test_a_world_locked_twice(self):
        multiworld = MultiWorld(GAMES)
        self.refused(multiworld, make(multiworld, 4, ["Alice-Celeste"], sync=[["Alice-Celeste", "Bob-Yacht"]]),
                     "locked more than once")

    def test_a_small_syncLock(self):
        multiworld = MultiWorld(GAMES)
        self.refused(multiworld, make(multiworld, 4, sync=[["Alice-Celeste"]]), "at least two worlds")

    def test_keys_min_above_max(self):
        multiworld = MultiWorld(GAMES)
        self.refused(multiworld, make(multiworld, 4, ["Alice-Celeste"], least=3, most=2), "keys_min")

    def test_too_many_keys(self):
        many = {f"W{n}": "Celeste 64" for n in range(9)}
        multiworld = MultiWorld({**many, "Open": "Yacht Dice", "Lockageddon": GAME}, pick=lambda low, high: high)
        self.refused(multiworld, make(multiworld, 11, list(many), least=16, most=16), "at most 128 keys")

    def test_keys_per_slot_checks(self):
        multiworld = MultiWorld(GAMES)
        self.refused(multiworld, make(multiworld, 4, ["Alice-Celeste"], per_slot={"Bob-Yacht": "2"}),
                     "not a locked world")
        self.refused(multiworld, make(multiworld, 4, ["Alice-Celeste"], per_slot={"Alice-Celeste": "x"}),
                     "not a number")
        self.refused(multiworld, make(multiworld, 4, ["Alice-Celeste"], per_slot={"Alice-Celeste": "3-1"}),
                     "between 1 and 16")
        self.refused(multiworld, make(multiworld, 4, sync=[["Alice-Celeste", "Bob-Yacht"]],
                                      per_slot={"Alice-Celeste": "1", "Bob-Yacht": "2"}), "name one of them")


class SeveralKeysTest(unittest.TestCase):
    def test_the_number_is_picked_per_world_in_its_range(self):
        asked = []

        def pick(low, high):
            asked.append((low, high))
            return high

        multiworld = MultiWorld(GAMES, pick)
        world = make(multiworld, 4, ["Alice-Celeste", "Bob-Yacht"], least=1, most=3, per_slot={"Bob-Yacht": "2-4"})
        world.generate_early()
        self.assertEqual([(1, 3), (2, 4)], asked)
        self.assertEqual(7, len(world.locks))
        self.assertEqual(["Lockageddon Key 1", "Lockageddon Key 2", "Lockageddon Key 3"], world.keys_of[1])
        self.assertEqual(4, len(world.keys_of[2]))

    def test_a_syncLock_key_opens_all_its_worlds(self):
        multiworld = MultiWorld(GAMES, lambda low, high: 2)
        world = make(multiworld, 4, ["Alice-Celeste"], sync=[["Carol-Ship", "Bob-Yacht"]])
        world.generate_early()
        self.assertEqual({"Lockageddon Key 1": [("Alice-Celeste", 1)], "Lockageddon Key 2": [("Alice-Celeste", 1)],
                          "Lockageddon Key 3": [("Bob-Yacht", 2), ("Carol-Ship", 3)],
                          "Lockageddon Key 4": [("Bob-Yacht", 2), ("Carol-Ship", 3)]}, world.locks)
        self.assertEqual(["Lockageddon Key 3", "Lockageddon Key 4"], world.keys_of[2])
        self.assertEqual(world.keys_of[2], world.keys_of[3])


class PoolAndRegionsTest(unittest.TestCase):
    def setUp(self):
        self.multiworld = MultiWorld(GAMES, lambda low, high: 2)
        self.world = make(self.multiworld, 4, ["Alice-Celeste", "Bob-Yacht"], early=1)
        self.world.generate_early()
        self.world.create_regions()
        self.world.create_items()

    def test_the_pool_stays_even(self):
        locations = [loc for region in self.multiworld.regions for loc in region.locations]
        self.assertEqual(4, len(locations))
        self.assertEqual(len(locations), len(self.multiworld.itempool))
        self.assertEqual(set(self.world.locks), {item.name for item in self.multiworld.itempool})
        self.assertTrue(all(item.classification == ItemClassification.progression
                            for item in self.multiworld.itempool))

    def test_a_location_is_reached_by_its_key_only(self):
        menu = self.multiworld.regions[0]
        self.assertEqual(4, len(menu.exits))
        gate = next(e for e in menu.exits if e.name == "Lockageddon Key 2")
        self.assertEqual("Behind Lockageddon Key 2", gate.target.name)
        self.assertEqual(["Key Location 2"], [loc.name for loc in gate.target.locations])
        self.assertTrue(gate.rule(State([("Lockageddon Key 2", 4)])))
        self.assertFalse(gate.rule(State([("Lockageddon Key 1", 4)])))

    def test_early_keys(self):
        self.assertEqual({key: 1 for key in self.world.locks}, self.multiworld.early_items[4])

    def test_ids_are_unique_and_named(self):
        self.assertEqual(len(set(Lockageddon.location_name_to_id.values())), len(Lockageddon.location_name_to_id))
        ids = list(Lockageddon.item_name_to_id.values())
        self.assertEqual(len(ids), len(set(ids)))
        self.assertIn(self.world.get_filler_item_name(), Lockageddon.item_name_to_id)


class LockRuleTest(unittest.TestCase):
    """The rule on a locked world's origin region, set in stage_pre_fill: any one of its keys opens it."""

    def test_any_one_key_opens(self):
        RULES.clear()
        multiworld = MultiWorld(GAMES, lambda low, high: 2)
        world = make(multiworld, 4, ["Alice-Celeste"], sync=[["Bob-Yacht", "Carol-Ship"]])
        world.generate_early()
        for player in (1, 2, 3):
            origin = SimpleNamespace(locations=[f"loc{player}"], exits=[f"exit{player}"])
            multiworld.worlds[player].region = origin
        Lockageddon.stage_pre_fill(multiworld)
        spots = {spot for spot, _ in RULES}
        self.assertEqual({"loc1", "exit1", "loc2", "exit2", "loc3", "exit3"}, spots)
        rule = lambda spot: next(r for s, r in RULES if s == spot)
        self.assertFalse(rule("loc1")(State()))
        self.assertTrue(rule("loc1")(State([("Lockageddon Key 1", 4)])))
        self.assertTrue(rule("exit1")(State([("Lockageddon Key 2", 4)])))
        self.assertFalse(rule("exit1")(State([("Lockageddon Key 3", 4)])))
        # the SyncLock's key opens both of its worlds
        for spot in ("loc2", "loc3"):
            self.assertTrue(rule(spot)(State([("Lockageddon Key 4", 4)])))
            self.assertFalse(rule(spot)(State([("Lockageddon Key 1", 4)])))


class StateTest(unittest.TestCase):
    def setUp(self):
        multiworld = MultiWorld(GAMES, lambda low, high: 2)
        self.world = make(multiworld, 4, ["Alice-Celeste"], sync=[["Bob-Yacht", "Carol-Ship"]])
        self.world.generate_early()

    def test_collect_marks_every_opened_world_stale(self):
        state = State()
        self.world.collect(state, Item("Lockageddon Key 3", ItemClassification.progression, 0, 4))
        self.assertEqual({2: True, 3: True}, state.stale)

    def test_remove_closes_the_worlds(self):
        state = State()
        state.reachable_regions = {2: {"Menu"}, 3: {"Menu"}}
        state.blocked_connections = {2: {"x"}, 3: {"y"}}
        self.world.remove(state, Item("Lockageddon Key 3", ItemClassification.progression, 0, 4))
        self.assertEqual({2: set(), 3: set()}, state.reachable_regions)
        self.assertEqual({2: set(), 3: set()}, state.blocked_connections)
        self.assertEqual({2: True, 3: True}, state.stale)

    def test_another_item_changes_nothing(self):
        state = State()
        self.world.collect(state, Item("Sword", ItemClassification.progression, 0, 1))
        self.assertEqual({}, state.stale)

    def test_a_world_without_generate_early(self):
        world = Lockageddon(MultiWorld({"Lockageddon": GAME}), 1)
        state = State()
        self.assertTrue(world.collect(state, Item("Lockageddon Key 1", ItemClassification.progression, 0, 1)))
        self.assertEqual({"locks": {}}, world.fill_slot_data())


class SlotDataTest(unittest.TestCase):
    def test_slot_data(self):
        multiworld = MultiWorld(GAMES)
        world = make(multiworld, 4, ["Alice-Celeste"], sync=[["Bob-Yacht", "Carol-Ship"]])
        world.generate_early()
        self.assertEqual({"locks": {
            "Lockageddon Key 1": {"slots": ["Alice-Celeste"], "location": "Key Location 1",
                                  "location_id": 7_600_000},
            "Lockageddon Key 2": {"slots": ["Bob-Yacht", "Carol-Ship"], "location": "Key Location 2",
                                  "location_id": 7_600_001}}}, world.fill_slot_data())


if __name__ == "__main__":
    unittest.main()
