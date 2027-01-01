"""logic_run.py without Archipelago: small stand-ins for the multiworld, its worlds, items, locations and states.

Run from the repository: python -m unittest discover -s archipelago/tests
"""
import enum
import io
import json
import math
import os
import random
import sys
import types
import unittest
from collections import Counter
from contextlib import redirect_stdout
from unittest import mock

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))

import logic_run  # noqa: E402


class Flag(enum.IntFlag):
    filler = 0
    progression = 1
    useful = 2
    trap = 4
    skip_balancing = 8


class Item:
    def __init__(self, name, classification, code, player):
        self.name = name
        self.classification = classification
        self.code = code
        self.player = player
        self.location = None

    @property
    def advancement(self) -> bool:
        return Flag.progression in self.classification


class World:
    """A world whose items are [items] (ID -> name); those in [progression] are made progression, the rest filler."""

    def __init__(self, player, items, progression=()):
        self.player = player
        self.item_id_to_name = dict(items)
        self.ids = {name: code for code, name in items.items()}
        self.progression = set(progression)
        self.made = 0

    def create_item(self, name):
        self.made += 1
        if name == "Broken":
            raise RuntimeError("this world can't make it")
        kind = Flag.progression if name in self.progression else Flag.filler
        return Item(name, kind, self.ids[name], self.player)

    def collect(self, state, item) -> bool:
        if item.advancement:
            state.prog[item.name, self.player] += 1
            return True
        return False


class LocksWorld(World):
    """World Locks: a key collected makes the world it locks stale."""

    def __init__(self, player, locks):
        super().__init__(player, {7000 + i: key for i, key in enumerate(locks)}, progression=locks)
        self.locks = locks

    def collect(self, state, item) -> bool:
        changed = super().collect(state, item)
        if changed:
            state.stale[self.locks[item.name]] = True
        return changed


class Location:
    def __init__(self, name, player, address, rule=lambda state: True, item=None):
        self.name = name
        self.player = player
        self.address = address
        self.rule = rule
        self.item = item

    def can_reach(self, state) -> bool:
        return self.rule(state)


class State:
    def __init__(self, multiworld):
        self.multiworld = multiworld
        self.prog = Counter()
        self.stale = {player: True for player in multiworld.worlds}
        self.reachable_regions = {player: set() for player in multiworld.worlds}
        for items in multiworld.precollected_items.values():
            for item in items:
                self.collect(item, True)

    def collect(self, item, prevent_sweep=False, location=None) -> bool:
        changed = self.multiworld.worlds[item.player].collect(self, item)
        self.stale[item.player] = True
        return changed

    def copy(self):
        other = object.__new__(State)
        other.multiworld = self.multiworld
        other.prog = Counter(self.prog)
        other.stale = dict(self.stale)
        other.reachable_regions = {p: set(r) for p, r in self.reachable_regions.items()}
        return other

    def has(self, name, player, count=1) -> bool:
        return self.prog[name, player] >= count

    def update_reachable_regions(self, player):
        self.stale[player] = False
        self.multiworld.grow(self, player)


class MultiWorld:
    def __init__(self, worlds, locations):
        self.worlds = worlds
        self.player_ids = tuple(sorted(p for p, w in worlds.items()))
        self.player_name = {p: f"P{p}" for p in worlds}
        self.game = {p: f"Game{p}" for p in worlds}
        self.precollected_items = {p: [] for p in worlds}
        self.locations = locations
        self.groups = {}

    def get_locations(self, player=None):
        return [location for location in self.locations if player is None or location.player == player]

    def push_precollected(self, item):
        self.precollected_items[item.player].append(item)

    def grow(self, state, player):
        pass


def setUpModule():
    stub = types.ModuleType("BaseClasses")
    stub.CollectionState = State
    sys.modules["BaseClasses"] = stub


def tearDownModule():
    sys.modules.pop("BaseClasses", None)


def seed(locations, precollected=None, spheres=None) -> logic_run.Seed:
    decoded = {"locations": locations, "precollected_items": precollected or {}}
    if spheres is not None:
        decoded["spheres"] = spheres
    return logic_run.Seed(decoded)


class KeysTest(unittest.TestCase):
    """A1: the keys found open a locked world's locations and regions."""

    def setUp(self):
        self.world = World(1, {100: "Sword"})
        self.locks = LocksWorld(7, {"World Key 1": 1})
        self.locked = Location("Behind the lock", 1, 10, lambda state: state.has("World Key 1", 7))
        self.multiworld = MultiWorld({1: self.world, 7: self.locks}, [self.locked])
        self.logic = logic_run.Logic(self.multiworld, {})

    def test_a_key_found_opens_its_world(self):
        locks = self.logic.locks({"locks": {"slot": 7, "items": [7000]}})
        state = self.logic.state(1, [], locks)
        self.assertEqual([10], self.logic.available(1, state, set()))

    def test_no_key_keeps_it_closed(self):
        for asked in ({}, {"locks": None}, {"locks": {"slot": 7, "items": []}}):
            state = self.logic.state(1, [], self.logic.locks(asked))
            self.assertEqual([], self.logic.available(1, state, set()), asked)

    def test_a_slot_not_in_the_multiworld_gives_no_keys(self):
        with redirect_stdout(io.StringIO()):
            self.assertIsNone(self.logic.locks({"locks": {"slot": 99, "items": [7000]}}))

    def test_the_key_comes_after_the_first_question(self):
        state = self.logic.state(1, [], self.logic.locks({"locks": {"slot": 7, "items": []}}))
        self.assertEqual([], self.logic.available(1, state, set()))
        state = self.logic.state(1, [], self.logic.locks({"locks": {"slot": 7, "items": [7000]}}))
        self.assertEqual([10], self.logic.available(1, state, set()))


class Region:
    def __init__(self, name, rule):
        self.name = name
        self.rule = rule

    def can_reach(self, state) -> bool:
        return self.rule(state)


class OpenersTest(unittest.TestCase):
    """Which single item still to come opens each blocked region."""

    def setUp(self):
        logic_run.OPENERS.clear()
        names = {100: "Sword", 101: "Boots", 102: "Wing", 103: "Rope"}
        self.world = World(1, names, progression=list(names.values()))
        place = lambda name, code, owner=1: Item(name, Flag.progression, code, owner)
        locations = [
            Location("A", 1, 10, item=place("Sword", 100)),
            Location("B", 2, 11, item=place("Boots", 101)),
            Location("C", 2, 12, item=place("Wing", 102)),
            Location("D", 1, 13, item=place("Rope", 103, 2)),
            Location("E", 1, 14, item=Item("Coin", Flag.filler, 104, 1)),
        ]
        self.multiworld = MultiWorld({1: self.world, 2: World(2, {})}, locations)
        logic_run.MAP_REGIONS[1] = [
            Region("Start", lambda state: True),
            Region("Cave", lambda state: state.has("Sword", 1)),
            Region("Sky", lambda state: state.has("Wing", 1) and state.has("Boots", 1)),
            Region("Moat", lambda state: state.has("Sword", 1) or state.has("Rope", 1)),
        ]

    def ask(self, items):
        logic = logic_run.Logic(self.multiworld, {})
        state = logic.state(1, items)
        reached = logic_run.reached_regions(self.multiworld, 1, state)
        return logic_run.openers(self.multiworld, 1, state, Counter(items), reached)

    def test_a_single_item_opens_a_region(self):
        self.assertEqual({1: [100], 3: [100]}, self.ask([]))

    def test_two_needed_together_name_none_alone(self):
        self.assertNotIn(2, self.ask([]))

    def test_the_second_of_two_is_named_once_the_first_is_there(self):
        self.assertEqual({2: [101]}, self.ask([100, 102]))

    def test_nothing_blocked_nothing_named(self):
        self.assertEqual({}, self.ask([100, 101, 102]))

    def test_another_worlds_item_does_not_count_for_the_slot(self):
        self.assertNotIn(103, [code for codes in self.ask([]).values() for code in codes])


class CollectTest(unittest.TestCase):
    """A5: the seed's classification, items a world can't make, regions worked out again, the kept state (A28)."""

    def test_the_seeds_classification_counts(self):
        world = World(1, {100: "Strawberry"})  # makes every further copy filler, as Celeste 64 does after its build
        location = Location("Summit", 1, 10, lambda state: state.has("Strawberry", 1, 2))
        multiworld = MultiWorld({1: world}, [location])
        without = logic_run.Logic(multiworld, {})
        self.assertEqual([], without.available(1, without.state(1, [100, 100]), set()))
        with_flags = logic_run.Logic(multiworld, {1: {100: int(Flag.progression)}})
        self.assertEqual([10], with_flags.available(1, with_flags.state(1, [100, 100]), set()))

    def test_flags_keep_the_other_bits(self):
        world = World(1, {100: "Thing"})
        world.create_item = lambda name: Item(name, Flag.skip_balancing, 100, 1)
        item = logic_run.make_item(world, 100, int(Flag.progression))
        self.assertEqual(Flag.progression | Flag.skip_balancing, item.classification)

    def test_the_strongest_copy_counts(self):
        multiworld = MultiWorld({1: World(1, {}), 2: World(2, {})}, [])
        found = logic_run.seed_flags(multiworld, seed({1: {10: (100, 2, 0), 11: (100, 2, 1)}, 2: {20: (101, 1, 2)}}))
        self.assertEqual({2: {100: 1}, 1: {101: 2}}, found)

    def test_an_item_its_world_cant_make_is_left_out(self):
        world = World(1, {100: "Broken", 101: "Sword"}, progression={"Sword"})
        location = Location("Cave", 1, 10, lambda state: state.has("Sword", 1))
        logic = logic_run.Logic(MultiWorld({1: world}, [location]), {})
        output = io.StringIO()
        with redirect_stdout(output):
            state = logic.state(1, [100, 101, 999])
        self.assertEqual([10], logic.available(1, state, set()))
        self.assertIn("can't make item 100", output.getvalue())
        self.assertIn("has no item 999", output.getvalue())

    def test_regions_are_worked_out_until_they_stop_growing(self):
        world = World(1, {})
        location = Location("Far", 1, 10, lambda state: len(state.reachable_regions[1]) >= 3)
        multiworld = MultiWorld({1: world}, [location])

        def grow(state, player):
            # One region more each time it is worked out, up to three (what one pass of Archipelago's misses)
            regions = state.reachable_regions[player]
            if len(regions) < 3:
                regions.add(len(regions))

        multiworld.grow = grow
        logic = logic_run.Logic(multiworld, {})
        self.assertEqual([10], logic.available(1, logic.state(1, []), set()))

    def test_events_open_the_next(self):
        world = World(1, {}, progression={"Door", "Lever"})
        world.ids = {"Door": None, "Lever": None}
        lever = Location("Lever", 1, None, item=Item("Lever", Flag.progression, None, 1))
        door = Location("Door", 1, None, lambda state: state.has("Lever", 1), item=Item("Door", Flag.progression, None, 1))
        room = Location("Room", 1, 10, lambda state: state.has("Door", 1))
        logic = logic_run.Logic(MultiWorld({1: world}, [door, lever, room]), {})
        self.assertEqual([10], logic.available(1, logic.state(1, []), set()))

    def test_a_kept_state_collects_only_what_is_new(self):
        world = World(1, {100: "A", 101: "B"}, progression={"A", "B"})
        logic = logic_run.Logic(MultiWorld({1: world}, []), {})
        first = logic.state(1, [100])
        self.assertEqual(1, world.made)
        second = logic.state(1, [100, 101])
        self.assertIs(first, second)
        self.assertEqual(2, world.made)
        third = logic.state(1, [101])  # fewer: made anew
        self.assertIsNot(second, third)
        self.assertEqual(3, world.made)
        self.assertFalse(third.has("A", 1))

    def test_a_failed_question_isnt_kept(self):
        world = World(1, {100: "A"}, progression={"A"})
        multiworld = MultiWorld({1: world}, [Location("Bad", 1, None, lambda state: 1 / 0, item=Item("E", 1, None, 1))])
        logic = logic_run.Logic(multiworld, {})
        with self.assertRaises(ZeroDivisionError):
            logic.state(1, [100])
        self.assertNotIn(1, logic.kept)


class FinishableTest(unittest.TestCase):
    """Whether a slot's goal is in reach with the items it has: its world's completion condition."""

    def setUp(self):
        self.world = World(1, {100: "Crown", 101: "Sword"}, progression={"Crown", "Sword"})
        self.multiworld = MultiWorld({1: self.world}, [Location("Throne", 1, 10, lambda state: state.has("Sword", 1))])
        self.multiworld.completion_condition = {1: lambda state: state.has("Crown", 1)}
        self.logic = logic_run.Logic(self.multiworld, {})

    def test_the_goal_in_reach_with_what_it_has(self):
        self.assertTrue(self.logic.finishable(1, self.logic.state(1, [100])))

    def test_not_with_what_it_could_still_find(self):
        # The crown is somewhere in its world, not received yet
        self.assertFalse(self.logic.finishable(1, self.logic.state(1, [101])))

    def test_a_condition_that_fails_is_left_out_and_said_once(self):
        self.multiworld.completion_condition = {1: lambda state: 1 / 0}
        output = io.StringIO()
        with redirect_stdout(output):
            state = self.logic.state(1, [101])
            self.assertIsNone(self.logic.finishable(1, state))
            self.assertIsNone(self.logic.finishable(1, state))
        # The available checks are answered all the same
        self.assertEqual([10], self.logic.available(1, state, set()))
        self.assertEqual(1, output.getvalue().count("whether its goal is in reach can't be told"))


class SelfCheckTest(unittest.TestCase):
    """A6: the seed's spheres replayed against the rebuilt rules; A5: the seed's items and starting inventory."""

    def build(self, rule_12):
        self.world = World(1, {100: "Key", 101: "Other", 102: "Gem"}, progression={"Key", "Other"})
        self.locations = [
            Location("L10", 1, 10),
            Location("L11", 1, 11, lambda state: state.has("Key", 1)),
            Location("L12", 1, 12, rule_12),
        ]
        self.multiworld = MultiWorld({1: self.world}, self.locations)

    def prepare(self, spheres, precollected=None):
        placed = {1: {10: (100, 1, 1), 11: (101, 1, 1), 12: (102, 1, 0)}}
        with redirect_stdout(io.StringIO()) as output:
            result = logic_run.prepare(self.multiworld, seed(placed, precollected, spheres))
        return result, output.getvalue()

    def test_a_rebuild_that_fits(self):
        self.build(lambda state: state.has("Other", 1))
        (answered, mismatches, flags), _ = self.prepare([{1: {10}}, {1: {11}}, {1: {12}}])
        self.assertEqual({1}, answered)
        self.assertEqual({}, mismatches)
        self.assertEqual({1: {100: 1, 101: 1, 102: 0}}, flags)
        # The seed's items are on the rebuilt locations
        self.assertEqual("Key", self.locations[0].item.name)

    def test_a_rebuild_that_doesnt_fit_is_named_and_still_answered(self):
        self.build(lambda state: state.has("Missing", 1))
        (answered, mismatches, _), log = self.prepare([{1: {10}}, {1: {12}}, {1: {11}}])
        self.assertEqual({1}, answered)
        line = mismatches[1]
        self.assertTrue(line.startswith("sphere 2 of 3: L12 isn't reachable"), line)
        self.assertNotIn("\n", line)
        self.assertLessEqual(len(line), 300)
        self.assertIn("its rebuild doesn't fit the seed", log)

    def test_the_last_sphere_may_be_what_nothing_reaches(self):
        self.build(lambda state: state.has("Missing", 1))
        (_, mismatches, _), _ = self.prepare([{1: {10}}, {1: {11}}, {1: {12}}])
        self.assertEqual({}, mismatches)

    def test_no_spheres_no_check(self):
        self.build(lambda state: state.has("Missing", 1))
        (_, mismatches, _), log = self.prepare(None)
        self.assertEqual({}, mismatches)
        self.assertIn("no spheres", log)

    def test_the_seeds_starting_items_are_added(self):
        self.build(lambda state: True)
        self.locations[1].rule = lambda state: state.has("Key", 1)
        self.prepare([], precollected={1: [100]})
        self.assertEqual(["Key"], [item.name for item in self.multiworld.precollected_items[1]])

    def test_a_rebuilt_starting_item_the_seed_hasnt_is_a_mismatch(self):
        self.build(lambda state: True)
        self.multiworld.precollected_items[1].append(Item("Other", Flag.progression, 101, 1))
        (_, mismatches, _), _ = self.prepare([])
        self.assertEqual("its starting inventory has Other, the seed's hasn't", mismatches[1])

    def test_a_slot_whose_locations_differ_isnt_answered(self):
        self.build(lambda state: True)
        self.locations.append(Location("L13", 1, 13))
        (answered, mismatches, _), _ = self.prepare([{1: {10}}])
        self.assertEqual(set(), answered)
        self.assertEqual({}, mismatches)


def chain(node) -> tuple:
    """[node] in short: (slot, location, its state, its "by" or its note, the items it waits for: (item, player,
    copies, the checks that hold them, in short))."""
    needs = [(need["item"], need["player"], need["copies"], [chain(at) for at in need["at"]]) for need in node["needs"]]
    return node["slot"], node["location"], node["state"], node["by"] or node["note"], needs


def checks(node) -> list:
    """Every check of the chain from [node] in the answer's order: each before the items it waits for, those in order,
    each with its places in order."""
    found = [node]
    for need in node["needs"]:
        for at in need["at"]:
            found.extend(checks(at))
    return found


def item_chain(found) -> tuple:
    """[found] (the answer where an item lies) in short: (how many copies placed, its item in short as chain has it)."""
    need = found["item"]
    return found["placed"], (need["item"], need["player"], need["copies"], [chain(at) for at in need["at"]])


def items_away(node) -> float:
    """How many items the check [node] is away by its chain, the fewest: each round through all its checks (each by what
    it is, so a loop or one that stands again is the one in full) brings some nearer, until none gets nearer."""
    nodes = {}
    for one in checks(node):
        if one["needs"] or one["state"] == "REACHABLE":
            nodes[one["slot"], one["location"]] = one
    away = {}
    changed = True
    while changed:
        changed = False
        for key, one in nodes.items():
            each = [1 + min((away.get((at["slot"], at["location"]), math.inf) for at in need["at"]), default=math.inf)
                    for need in one["needs"]]
            items = 0 if not each else min(each) if one["by"] == "ANY" else sum(each) + one["more"]
            if items < away.get(key, math.inf):
                away[key] = items
                changed = True
    return away.get((node["slot"], node["location"]), math.inf)


def random_multiworld(dice) -> tuple:
    """Three slots of 12 locations each, an item in each, most behind one or two items (either or both); and the
    question about a location of the first, by how it is asked."""
    names = {slot: {slot * 100 + n: f"I{slot}-{n}" for n in range(6)} for slot in (1, 2, 3)}

    def rule(slot):
        needed = dice.sample(sorted(names[slot].values()), 2)
        kind = dice.choice(["free", "one", "either", "both", "both"])
        if kind == "free":
            return lambda state: True
        if kind == "one":
            return lambda state: state.has(needed[0], slot)
        some = any if kind == "either" else all
        return lambda state: some(state.has(name, slot) for name in needed)

    locations = []
    for slot in names:
        for n in range(12):
            owner = dice.choice([1, 2, 3])
            code = dice.choice(sorted(names[owner]))
            locations.append(Location(f"L{slot}-{n}", slot, slot * 1000 + n, rule(slot),
                                      Item(names[owner][code], Flag.progression, code, owner)))
    worlds = {slot: World(slot, names[slot], progression=set(names[slot].values())) for slot in names}
    slots = [{"slot": slot, "items": [], "checked": []} for slot in names]

    def asked(how):
        return {"slots": slots, "blocked": {"slot": 1, "location": 1000, "most": 99, how: True}}

    return logic_run.Logic(MultiWorld(worlds, locations), {}), asked


class BlockedTest(unittest.TestCase):
    """What blocks a check, or where an item lies: the chain across the slots to what would open it."""

    def setUp(self):
        logic_run.MAP_REGIONS.clear()
        one = World(1, {100: "Claw", 101: "Rope", 102: "Lamp", 103: "Atlas", 104: "Bell", 105: "Key"},
                    progression={"Claw", "Rope", "Lamp", "Atlas", "Bell", "Key"})
        two = World(2, {200: "Wheel", 201: "Gear"}, progression={"Wheel", "Gear"})
        three = World(3, {300: "Jetpack", 301: "Coin"}, progression={"Jetpack"})
        place = lambda name, code, owner, kind=Flag.progression: Item(name, kind, code, owner)
        has = lambda name, player: lambda state: state.has(name, player)
        self.shrine = Location("Shrine", 2, 20, has("Wheel", 2), place("Claw", 100, 1))
        self.locations = [
            Location("Crystal Heart", 1, 10, has("Claw", 1)),
            self.shrine,
            Location("Tower", 3, 30, has("Jetpack", 3), place("Wheel", 200, 2)),
            Location("Meadow", 1, 11, item=place("Jetpack", 300, 3)),
            Location("Vault", 1, 12, lambda state: state.has("Rope", 1) and state.has("Lamp", 1)),
            Location("Dock", 2, 21, item=place("Rope", 101, 1)),
            Location("Cliff", 3, 31, item=place("Lamp", 102, 1)),
            Location("Gate", 1, 13, lambda state: state.has("Rope", 1) and state.has("Lamp", 1)
                     and (state.has("Atlas", 1) or state.has("Bell", 1))),
            Location("Library", 2, 22, has("Gear", 2), place("Atlas", 103, 1)),
            Location("Belfry", 3, 32, item=place("Bell", 104, 1)),
            Location("Pit", 2, 24, has("Wheel", 2), place("Bell", 104, 1)),
            Location("Sealed", 1, 14, has("Nothing", 1)),
            Location("Fork", 1, 15, lambda state: (state.has("Atlas", 1) and state.has("Bell", 1))
                     or (state.has("Rope", 1) and state.has("Lamp", 1))),
            Location("Cave", 2, 23, has("Gear", 2), place("Key", 105, 1)),
            Location("Ledge", 1, 16, has("Key", 1), place("Gear", 201, 2)),
            Location("Bank", 3, 34, has("Coin", 3)),
            Location("Purse", 1, 17, item=place("Coin", 301, 3, Flag.filler)),
            Location("Hall", 1, 18,
                     lambda state: state.has("Lamp", 1) or state.has("Atlas", 1) or state.has("Bell", 1)),
            Location("Summit", 1, 19, lambda state: state.has("Claw", 1) or state.has("Bell", 1)),
        ]
        self.multiworld = MultiWorld({1: one, 2: two, 3: three}, self.locations)
        self.logic = logic_run.Logic(self.multiworld, {})

    def ask(self, slot, location, checked=None, slots=(1, 2, 3), answered=(1, 2, 3), seconds=20, **question):
        entries = [{"slot": s, "items": [], "checked": (checked or {}).get(s, [])} for s in slots]
        asked = {"slots": entries, "blocked": {"slot": slot, "location": location, **question}}
        with redirect_stdout(io.StringIO()):
            return logic_run.blocked(self.logic, set(answered), asked, seconds)

    def ask_item(self, slot, item, checked=None, slots=(1, 2, 3), answered=(1, 2, 3), seconds=20, **question):
        entries = [{"slot": s, "items": [], "checked": (checked or {}).get(s, [])} for s in slots]
        asked = {"slots": entries, "blocked_item": {"slot": slot, "item": item, **question}}
        with redirect_stdout(io.StringIO()):
            return logic_run.blocked_item(self.logic, set(answered), asked, seconds)

    def test_a_reachable_check(self):
        self.assertEqual((1, 11, "REACHABLE", None, []), chain(self.ask(1, 11)))

    def test_a_checked_check(self):
        self.assertEqual((1, 11, "CHECKED", None, []), chain(self.ask(1, 11, checked={1: [11]})))

    def test_one_item_alone_in_another_slots_reachable_check(self):
        self.assertEqual(
            (3, 30, "BLOCKED", "ANY", [(300, 3, 1, [(1, 11, "REACHABLE", None, [])])]),
            chain(self.ask(3, 30)),
        )

    def test_an_item_in_a_checked_location_isnt_to_come(self):
        # The jetpack's check is made: it isn't one still to come (and the slot didn't receive it)
        self.assertEqual((3, 30, "BLOCKED", "NEVER", []), chain(self.ask(3, 30, checked={1: [11]})))

    def test_a_chain_of_three_slots_through_a_blocked_check(self):
        found = self.ask(1, 10)
        self.assertEqual(
            (1, 10, "BLOCKED", "ANY", [(100, 1, 1, [
                (2, 20, "BLOCKED", "ANY", [(200, 2, 1, [
                    (3, 30, "BLOCKED", "ANY", [(300, 3, 1, [(1, 11, "REACHABLE", None, [])])]),
                ])]),
            ])]),
            chain(found),
        )
        # As the tracker reads it: every field of BlockedCheck and BlockedItem
        self.assertEqual({"slot", "location", "state", "by", "needs", "more", "enough", "note", "ref", "again"},
                         set(found))
        self.assertEqual({"item", "player", "at", "copies"}, set(found["needs"][0]))
        json.dumps(found)

    def test_two_items_needed_together_are_enough(self):
        found = self.ask(1, 12)
        self.assertEqual((1, 12, "BLOCKED", "ALL"), chain(found)[:4])
        # Both lie in checks their slots reach now: by name
        self.assertEqual([102, 101], [need["item"] for need in found["needs"]])
        self.assertTrue(found["enough"])

    def test_needed_items_that_arent_enough(self):
        found = self.ask(1, 13)
        self.assertEqual((1, 13, "BLOCKED", "ALL"), chain(found)[:4])
        self.assertEqual([102, 101], [need["item"] for need in found["needs"]])
        self.assertFalse(found["enough"])

    def test_the_candidates_asked_by_halves(self):
        names = list(range(100))
        for wanted in ([], [0], [99], [3, 50, 51], names):
            asked = []

            def holds(some):
                asked.append(some)
                return any(name in wanted for name in some)

            self.assertEqual(wanted, logic_run.Blocked.each_of(names, holds))
            self.assertLess(len(asked), 200 if wanted == names else 45)
        self.assertEqual([], logic_run.Blocked.each_of([], lambda some: True))
        # Only together: none alone
        self.assertEqual([], logic_run.Blocked.each_of(names, lambda some: {4, 60} <= set(some)))

    def test_several_ways_name_nothing(self):
        self.assertEqual((1, 15, "BLOCKED", "UNCLEAR", []), chain(self.ask(1, 15)))

    def test_never_reached(self):
        self.assertEqual((1, 14, "BLOCKED", "NEVER", []), chain(self.ask(1, 14)))
        # A filler item doesn't count
        self.assertEqual((3, 34, "BLOCKED", "NEVER", []), chain(self.ask(3, 34)))

    def test_a_loop(self):
        self.assertEqual(
            (2, 23, "BLOCKED", "ANY", [(201, 2, 1, [
                (1, 16, "BLOCKED", "ANY", [(105, 1, 1, [(2, 23, "UNKNOWN", "LOOP", [])])]),
            ])]),
            chain(self.ask(2, 23)),
        )

    def test_the_depth_limit(self):
        self.assertEqual(
            (1, 10, "BLOCKED", "ANY", [(100, 1, 1, [
                (2, 20, "BLOCKED", "ANY", [(200, 2, 1, [(3, 30, "UNKNOWN", "DEPTH", [])])]),
            ])]),
            chain(self.ask(1, 10, depth=2)),
        )

    def test_the_most_items_and_places_named(self):
        found = self.ask(1, 18, most=2)
        # Those with a copy in a check its slot reaches now first, then by name: the atlas's check isn't reached
        self.assertEqual([104, 102], [need["item"] for need in found["needs"]])
        self.assertEqual(1, found["more"])
        bell = found["needs"][0]
        self.assertEqual(2, bell["copies"])
        # The check its slot reaches now first
        self.assertEqual([(3, 32, "REACHABLE"), (2, 24, "BLOCKED")],
                         [(at["slot"], at["location"], at["state"]) for at in bell["at"]])
        self.assertEqual([(3, 32)], [(at["slot"], at["location"]) for at in self.ask(1, 18, most=1)["needs"][0]["at"]])

    def test_a_check_worked_out_once_stands_again_as_that_only(self):
        found = self.ask(1, 19)
        bell, claw = found["needs"]
        self.assertEqual([104, 100], [bell["item"], claw["item"]])
        # The wheel lies in the tower: below the pit (the bell's) and below the shrine (the claw's)
        tower_by_the_pit = bell["at"][1]["needs"][0]["at"][0]
        tower_by_the_shrine = claw["at"][0]["needs"][0]["at"][0]
        self.assertEqual(
            (3, 30, "BLOCKED", "ANY", [(300, 3, 1, [(1, 11, "REACHABLE", None, [])])]),
            chain(tower_by_the_pit),
        )
        self.assertFalse(tower_by_the_pit["again"])
        # The second time: its state and number only, nothing it waits for
        self.assertEqual(
            logic_run.blocked_check(3, 30, "BLOCKED", ref=tower_by_the_pit["ref"], again=True),
            tower_by_the_shrine,
        )
        self.assertIsNotNone(tower_by_the_pit["ref"])
        # In the answer's order the one in full comes first
        nodes = checks(found)
        self.assertLess(nodes.index(tower_by_the_pit), nodes.index(tower_by_the_shrine))
        self.assertEqual(1, sum(node["again"] for node in nodes))

    def test_a_check_worked_out_stands_again_beyond_the_depth(self):
        # Right below the top the anchor's pier is worked out; below the bridle's stable it comes again two deep
        world = World(1, {1: "Anchor", 2: "Bridle", 3: "Chalk"}, progression={"Anchor", "Bridle", "Chalk"})
        has = lambda name: lambda state: state.has(name, 1)
        locations = [
            Location("Top", 1, 1, lambda state: state.has("Anchor", 1) or state.has("Bridle", 1)),
            Location("Pier", 1, 2, has("Chalk"), Item("Anchor", Flag.progression, 1, 1)),
            Location("Stable", 1, 3, has("Anchor"), Item("Bridle", Flag.progression, 2, 1)),
            Location("Quarry", 1, 4, item=Item("Chalk", Flag.progression, 3, 1)),
        ]
        logic = logic_run.Logic(MultiWorld({1: world}, locations), {})
        asked = {"slots": [{"slot": 1, "items": [], "checked": []}], "blocked": {"slot": 1, "location": 1, "depth": 2}}
        with redirect_stdout(io.StringIO()):
            found = logic_run.blocked(logic, {1}, asked, 20)
        self.assertEqual(
            (1, 1, "BLOCKED", "ANY", [
                (1, 1, 1, [(1, 2, "BLOCKED", "ANY", [(3, 1, 1, [(1, 4, "UNKNOWN", "DEPTH", [])])])]),
                # Two deep: the pier as it was worked out, not DEPTH
                (2, 1, 1, [(1, 3, "BLOCKED", "ANY", [(1, 1, 1, [(1, 2, "BLOCKED", None, [])])])]),
            ]),
            chain(found),
        )
        pier = found["needs"][0]["at"][0]
        again = found["needs"][1]["at"][0]["needs"][0]["at"][0]
        self.assertEqual((False, True), (pier["again"], again["again"]))
        self.assertEqual(pier["ref"], again["ref"])

    def test_refs_are_distinct_and_leaves_have_none(self):
        # Worked out again and again, a loop, the depth, the time
        for found in (self.ask(1, 19), self.ask(1, 18), self.ask(2, 23), self.ask(1, 10, depth=2),
                      self.ask(1, 10, seconds=-1)):
            nodes = checks(found)
            whole = [node for node in nodes if not node["again"] and node["ref"] is not None]
            self.assertEqual(len(whole), len({node["ref"] for node in whole}))
            # Each check stands in full once
            self.assertEqual(len(whole), len({(node["slot"], node["location"]) for node in whole}))
            seen = set()
            for node in nodes:
                if node["note"] in ("LOOP", "DEPTH", "TIME"):
                    self.assertEqual((None, False), (node["ref"], node["again"]))
                elif node["again"]:
                    # Never before the one in full
                    self.assertIn(node["ref"], seen)
                    self.assertEqual([], node["needs"])
                else:
                    self.assertIsNotNone(node["ref"])
                    seen.add(node["ref"])

    def test_resolved_fully_follows_every_way_to_its_end(self):
        # As deep as the chain goes, whatever depth is asked
        self.assertEqual((2, 20, "UNKNOWN", "DEPTH", []), chain(self.ask(1, 10, depth=1))[4][0][3][0])
        self.assertEqual(chain(self.ask(1, 10)), chain(self.ask(1, 10, depth=1, full=True)))
        # Every item and every place, whatever most is asked
        found = self.ask(1, 18, most=1, full=True)
        self.assertEqual([104, 102, 103], [need["item"] for need in found["needs"]])
        self.assertEqual(0, found["more"])
        self.assertEqual([(3, 32), (2, 24)], [(at["slot"], at["location"]) for at in found["needs"][0]["at"]])
        # Its time runs out as any
        self.assertEqual((1, 10, "UNKNOWN", "TIME", []), chain(self.ask(1, 10, seconds=-1, full=True)))

    def test_the_limits_of_a_question_resolved_fully(self):
        asked = {"slots": [], "blocked": {"slot": 1, "location": 10, "depth": 2, "most": 1, "full": True}}
        with mock.patch.object(logic_run, "time", types.SimpleNamespace(monotonic=lambda: 0.0)):
            full = logic_run.Blocked(self.logic, {1, 2, 3}, asked)
            asked["blocked"]["full"] = False
            usual = logic_run.Blocked(self.logic, {1, 2, 3}, asked)
            given = logic_run.Blocked(self.logic, {1, 2, 3}, asked, seconds=5, most_nodes=7)
        self.assertEqual(
            (logic_run.BLOCKED_DEPTH, None, logic_run.BLOCKED_FULL_SECONDS, logic_run.BLOCKED_FULL_NODES),
            (full.depth, full.most, full.until, full.left),
        )
        self.assertEqual((2, 1, logic_run.BLOCKED_SECONDS, logic_run.BLOCKED_NODES),
                         (usual.depth, usual.most, usual.until, usual.left))
        self.assertEqual((5, 7), (given.until, given.left))

    def test_where_an_item_lies_resolved_fully(self):
        # Its copies' checks are one deep: with depth 1 and most 1 one is named and not followed
        self.assertEqual((2, (104, 1, 2, [(3, 32, "UNKNOWN", "DEPTH", [])])),
                         item_chain(self.ask_item(1, 104, depth=1, most=1)))
        # Fully: both, each followed to its end
        found = self.ask_item(1, 104, depth=1, most=1, full=True)
        self.assertEqual(item_chain(self.ask_item(1, 104)), item_chain(found))
        self.assertEqual(2, len(found["item"]["at"]))
        self.assertTrue(all(node["note"] != "DEPTH" for at in found["item"]["at"] for node in checks(at)))
        self.assertEqual((1, (100, 1, 1, [(2, 20, "UNKNOWN", "TIME", [])])),
                         item_chain(self.ask_item(1, 100, seconds=-1, full=True)))

    def test_the_nearest_way_only(self):
        # The bell in the belfry: the lamp would do too (not followed), the atlas isn't named, the pit isn't followed
        found = self.ask(1, 18, most=2, nearest=True)
        self.assertEqual(
            (1, 18, "BLOCKED", "ANY", [
                (104, 1, 2, [(3, 32, "REACHABLE", None, []), (2, 24, "UNKNOWN", "SKIPPED", [])]),
                (102, 1, 1, []),
            ]),
            chain(found),
        )
        self.assertEqual(1, found["more"])
        # Both of two needed together
        both = self.ask(1, 12, nearest=True)
        self.assertEqual(chain(self.ask(1, 12)), chain(both))
        # As deep as it goes, whatever depth is asked; resolved fully counts more
        self.assertEqual(self.ask(1, 10), self.ask(1, 10, depth=1, nearest=True))
        self.assertEqual(self.ask(1, 18, full=True), self.ask(1, 18, full=True, nearest=True))

    def test_the_nearest_way_where_nothing_waits_or_nothing_is_told(self):
        for asked in ((1, 11), (1, 14), (1, 15), (1, 999), (2, 23)):
            self.assertEqual(chain(self.ask(*asked)), chain(self.ask(*asked, nearest=True)), asked)
        self.assertEqual("CHECKED", self.ask(1, 11, checked={1: [11]}, nearest=True)["state"])
        self.assertIsNone(self.ask(2, 20, answered=(1, 3), nearest=True))

    def test_the_nearest_way_works_out_what_it_needs_only(self):
        looked = Counter()
        waits = logic_run.Blocked.waits

        def counted(work, slot, address):
            looked[slot, address] += 1
            return waits(work, slot, address)

        with mock.patch.object(logic_run.Blocked, "waits", counted):
            self.ask(1, 19, nearest=True)
        # Not the shrine, the pit and the tower behind the other items
        self.assertEqual({(1, 19): 1}, dict(looked))

    def test_where_the_nearest_copy_lies(self):
        self.assertEqual((2, (104, 1, 2, [(3, 32, "REACHABLE", None, []), (2, 24, "UNKNOWN", "SKIPPED", [])])),
                         item_chain(self.ask_item(1, 104, nearest=True)))
        for item in (100, 105, 999):
            self.assertEqual(item_chain(self.ask_item(1, item)), item_chain(self.ask_item(1, item, nearest=True)))
        self.assertEqual((2, (104, 1, 0, [])),
                         item_chain(self.ask_item(1, 104, checked={3: [32], 2: [24]}, nearest=True)))

    def test_the_nearest_way_out_of_time(self):
        self.assertEqual((1, 10, "UNKNOWN", "TIME", []), chain(self.ask(1, 10, seconds=-1, nearest=True)))
        self.assertEqual((1, (100, 1, 1, [(2, 20, "UNKNOWN", "TIME", [])])),
                         item_chain(self.ask_item(1, 100, seconds=-1, nearest=True)))
        clock = [0.0]
        self.shrine.rule = lambda state: clock.__setitem__(0, 100.0) or state.has("Wheel", 2)
        with mock.patch.object(logic_run, "time", types.SimpleNamespace(monotonic=lambda: clock[0])):
            found = self.ask(1, 10, nearest=True)
        self.assertEqual((1, 10, "BLOCKED", "ANY", [(100, 1, 1, [(2, 20, "UNKNOWN", "TIME", [])])]), chain(found))

    def test_the_nearest_way_found_once_the_checks_run_out(self):
        # The top: by the anchor (its pier needs the chalk and the drum) or by the bridle (its stable isn't looked at)
        names = {1: "Anchor", 2: "Bridle", 3: "Chalk", 4: "Drum"}
        world = World(1, names, progression=set(names.values()))
        has = lambda name: lambda state: state.has(name, 1)
        locations = [
            Location("Top", 1, 1, lambda state: state.has("Anchor", 1) or state.has("Bridle", 1)),
            Location("Pier", 1, 2, lambda state: state.has("Chalk", 1) and state.has("Drum", 1),
                     Item("Anchor", Flag.progression, 1, 1)),
            Location("Stable", 1, 3, has("Anchor"), Item("Bridle", Flag.progression, 2, 1)),
            Location("Quarry", 1, 4, item=Item("Chalk", Flag.progression, 3, 1)),
            Location("Attic", 1, 5, item=Item("Drum", Flag.progression, 4, 1)),
        ]
        logic = logic_run.Logic(MultiWorld({1: world}, locations), {})
        asked = {"slots": [{"slot": 1, "items": [], "checked": []}], "blocked": {"slot": 1, "location": 1}}
        found = logic_run.Nearest(logic, {1}, asked, 20, 2).check(1, 1)
        # The whole way by the anchor; the bridle is counted only: a nearer way may be there
        self.assertEqual((1, 1, "BLOCKED", "ANY", [
            (1, 1, 1, [(1, 2, "BLOCKED", "ALL", [
                (3, 1, 1, [(1, 4, "REACHABLE", None, [])]),
                (4, 1, 1, [(1, 5, "REACHABLE", None, [])]),
            ])]),
        ]), chain(found))
        self.assertEqual(1, found["more"])

    def test_the_nearest_way_is_the_fewest_items(self):
        # Made-up multiworlds: as many items as the fewest through all that resolved fully names
        ways = Counter()
        for number in range(150):
            logic, asked = random_multiworld(random.Random(number))
            with redirect_stdout(io.StringIO()):
                whole = logic_run.blocked(logic, {1, 2, 3}, asked("full"), 60)
                near = logic_run.blocked(logic, {1, 2, 3}, asked("nearest"), 60)
            fewest = items_away(whole)
            self.assertEqual(fewest, items_away(near), number)
            json.dumps(near)
            ways["none" if fewest == math.inf else "one" if fewest <= 1 else "several"] += 1
        self.assertGreater(min(ways["none"], ways["one"], ways["several"]), 10, ways)

    def test_a_slot_without_an_answer(self):
        # The claw's check is in a slot the logic has no answer for
        self.assertEqual(
            (1, 10, "BLOCKED", "ANY", [(100, 1, 1, [(2, 20, "UNKNOWN", "NO_LOGIC", [])])]),
            chain(self.ask(1, 10, answered=(1, 3))),
        )
        # The asked slot itself: no answer at all, or not among the slots asked about
        self.assertIsNone(self.ask(2, 20, answered=(1, 3)))
        self.assertEqual((1, 10, "UNKNOWN", "NO_LOGIC", []), chain(self.ask(1, 10, slots=(2, 3))))
        self.assertEqual((1, 999, "UNKNOWN", "NO_LOGIC", []), chain(self.ask(1, 999)))

    def test_out_of_time(self):
        self.assertEqual((1, 10, "UNKNOWN", "TIME", []), chain(self.ask(1, 10, seconds=-1)))
        # The time runs out while the claw's check is looked at: the root stands, the rest isn't worked out
        clock = [0.0]
        self.shrine.rule = lambda state: clock.__setitem__(0, 100.0) or state.has("Wheel", 2)
        with mock.patch.object(logic_run, "time", types.SimpleNamespace(monotonic=lambda: clock[0])):
            found = self.ask(1, 10)
        self.assertEqual((1, 10, "BLOCKED", "ANY", [(100, 1, 1, [(2, 20, "UNKNOWN", "TIME", [])])]), chain(found))

    def test_stopped_while_it_is_worked_out(self):
        self.addCleanup(logic_run.STOPPED.clear)
        # Once the claw's check is looked at; a world's failing rule is caught, this isn't
        self.shrine.rule = lambda state: logic_run.STOPPED.add(7) or state.has("Wheel", 2)
        for how in ({"full": True}, {"nearest": True}):
            logic_run.STOPPED.clear()
            asked = {"id": 7, "slots": [{"slot": slot} for slot in (1, 2, 3)],
                     "blocked": {"slot": 1, "location": 10, **how}}
            with self.assertRaises(logic_run.Stopped):
                logic_run.blocked(self.logic, {1, 2, 3}, asked)
            # Another question's stop says nothing of this one
            logic_run.STOPPED.clear()
            with redirect_stdout(io.StringIO()):
                self.assertIsNotNone(logic_run.blocked(self.logic, {1, 2, 3}, {**asked, "id": 8}))

    def test_the_kept_states_get_nothing_of_it(self):
        first = self.ask(1, 10)
        self.assertEqual(Counter(), self.logic.kept[1].state.prog)
        self.assertEqual(Counter(), self.logic.kept[3].state.prog)
        self.assertEqual(chain(first), chain(self.ask(1, 10)))
        state = self.logic.state(1, [])
        self.assertEqual([11, 17], self.logic.available(1, state, set()))

    def test_an_item_with_one_copy_behind_a_chain(self):
        found = self.ask_item(1, 100)
        self.assertEqual(
            (1, (100, 1, 1, [
                (2, 20, "BLOCKED", "ANY", [(200, 2, 1, [
                    (3, 30, "BLOCKED", "ANY", [(300, 3, 1, [(1, 11, "REACHABLE", None, [])])]),
                ])]),
            ])),
            item_chain(found),
        )
        # As the tracker reads it: every field of BlockedItemFound and BlockedItem
        self.assertEqual({"item", "placed"}, set(found))
        self.assertEqual({"item", "player", "at", "copies"}, set(found["item"]))
        json.dumps(found)

    def test_an_item_shows_what_a_check_needing_it_shows_below_it(self):
        for depth in (8, 2, 1):
            claw = self.ask(1, 10, depth=depth)["needs"][0]
            self.assertEqual(item_chain({"item": claw, "placed": 1}), item_chain(self.ask_item(1, 100, depth=depth)))
        # Depth 2: the claw's check is worked out, the wheel's isn't followed
        self.assertEqual(
            (1, (100, 1, 1, [(2, 20, "BLOCKED", "ANY", [(200, 2, 1, [(3, 30, "UNKNOWN", "DEPTH", [])])])])),
            item_chain(self.ask_item(1, 100, depth=2)),
        )

    def test_an_items_copies_reachable_first_most_cut_copies_count_all(self):
        # The bell: in the belfry (its slot reaches it now) and in the pit (behind the wheel)
        self.assertEqual([(3, 32, "REACHABLE"), (2, 24, "BLOCKED")],
                         [chain(at)[:3] for at in self.ask_item(1, 104)["item"]["at"]])
        found = self.ask_item(1, 104, most=1)
        self.assertEqual((2, (104, 1, 2, [(3, 32, "REACHABLE", None, [])])), item_chain(found))

    def test_an_item_whose_copies_are_all_found(self):
        self.assertEqual((2, (104, 1, 0, [])), item_chain(self.ask_item(1, 104, checked={3: [32], 2: [24]})))
        # One found: the other is still to come
        self.assertEqual([(2, 24)], [(at["slot"], at["location"])
                                     for at in self.ask_item(1, 104, checked={3: [32]})["item"]["at"]])

    def test_an_item_not_in_the_seed(self):
        self.assertEqual((0, (999, 1, 0, [])), item_chain(self.ask_item(1, 999)))
        # Another slot's item isn't this slot's: the claw is slot 1's
        self.assertEqual((0, (100, 2, 0, [])), item_chain(self.ask_item(2, 100)))

    def test_a_filler_item_is_found_too(self):
        # A check's chain names progression items only; asked about, any item is
        self.assertEqual((1, (301, 3, 1, [(1, 17, "REACHABLE", None, [])])), item_chain(self.ask_item(3, 301)))

    def test_an_item_of_a_slot_without_an_answer(self):
        self.assertIsNone(self.ask_item(2, 200, answered=(1, 3)))
        # A copy's slot without an answer
        self.assertEqual((1, (100, 1, 1, [(2, 20, "UNKNOWN", "NO_LOGIC", [])])),
                         item_chain(self.ask_item(1, 100, answered=(1, 3))))

    def test_an_item_out_of_time(self):
        self.assertEqual((1, (100, 1, 1, [(2, 20, "UNKNOWN", "TIME", [])])),
                         item_chain(self.ask_item(1, 100, seconds=-1)))
        # The time runs out while the wheel's check is looked at: the claw's check stands, the rest isn't worked out
        clock = [0.0]
        tower = self.locations[2]
        tower.rule = lambda state: clock.__setitem__(0, 100.0) or state.has("Jetpack", 3)
        with mock.patch.object(logic_run, "time", types.SimpleNamespace(monotonic=lambda: clock[0])):
            found = self.ask_item(1, 100)
        self.assertEqual(
            (1, (100, 1, 1, [(2, 20, "BLOCKED", "ANY", [(200, 2, 1, [(3, 30, "UNKNOWN", "TIME", [])])])])),
            item_chain(found),
        )


class BlockedKeysTest(unittest.TestCase):
    """What blocks a check behind a lock: the lock slot's key, still to come."""

    def setUp(self):
        locks = LocksWorld(7, {"World Key 1": 1})
        world = World(1, {100: "Sword"}, progression={"Sword"})
        locations = [
            Location("Behind the lock", 1, 10, lambda state: state.has("World Key 1", 7)),
            Location("Shop", 2, 20, item=Item("World Key 1", Flag.progression, 7000, 7)),
        ]
        self.logic = logic_run.Logic(MultiWorld({1: world, 2: World(2, {}), 7: locks}, locations), {})

    def ask(self, locks, checked=()):
        asked = {"slots": [{"slot": 1, "items": [], "checked": []}, {"slot": 2, "items": [], "checked": list(checked)}],
                 "blocked": {"slot": 1, "location": 10}}
        if locks is not None:
            asked["locks"] = locks
        with redirect_stdout(io.StringIO()):
            return logic_run.blocked(self.logic, {1, 2, 7}, asked)

    def test_the_key_still_to_come(self):
        self.assertEqual(
            (1, 10, "BLOCKED", "ANY", [(7000, 7, 1, [(2, 20, "REACHABLE", None, [])])]),
            chain(self.ask({"slot": 7, "items": []})),
        )

    def test_without_locks_no_key_counts(self):
        self.assertEqual((1, 10, "BLOCKED", "NEVER", []), chain(self.ask(None)))

    def test_the_key_found(self):
        self.assertEqual((1, 10, "REACHABLE", None, []), chain(self.ask({"slot": 7, "items": [7000]}, checked=[20])))

    def ask_item(self, checked=()):
        asked = {"slots": [{"slot": 1, "items": [], "checked": []}, {"slot": 2, "items": [], "checked": list(checked)}],
                 "locks": {"slot": 7, "items": []}, "blocked_item": {"slot": 7, "item": 7000}}
        with redirect_stdout(io.StringIO()):
            return logic_run.blocked_item(self.logic, {1, 2, 7}, asked)

    def test_where_the_key_lies(self):
        # Asked as the lock slot's item: the check that holds it, in another slot
        self.assertEqual((1, (7000, 7, 1, [(2, 20, "REACHABLE", None, [])])), item_chain(self.ask_item()))
        self.assertEqual((1, (7000, 7, 0, [])), item_chain(self.ask_item(checked=[20])))


class SayTest(unittest.TestCase):
    def test_an_answer_is_a_line_of_its_own(self):
        output = io.StringIO()
        with redirect_stdout(output):
            sys.stdout.write("a world's dot without a line end")
            logic_run.say({"ready": True, "slots": [], "mismatches": {"3": "x"}})
        lines = output.getvalue().split("\n")
        self.assertIn('[randogeddon-logic] {"ready": true, "slots": [], "mismatches": {"3": "x"}}', lines)


class QuestionsTest(unittest.TestCase):
    def test_a_stop_is_heard_beside_the_questions_until_the_input_ends(self):
        self.addCleanup(logic_run.STOPPED.clear)
        with mock.patch.object(sys, "stdin", io.StringIO('{"id": 1}\n{"stop": 1}\n\n{"id": 2}\n')):
            self.assertEqual(['{"id": 1}\n', "\n", '{"id": 2}\n'], list(logic_run.questions()))
        self.assertEqual({1}, logic_run.STOPPED)


class FreshTest(unittest.TestCase):
    def test_a_run_starts_from_the_state_of_the_import(self):
        # What a run before worked out in the same process (a zygote's, before its fork) is never taken
        logic_run.MAP_REGIONS[3] = ["Menu"]
        logic_run.OPENERS[3, (), ()] = {}
        with redirect_stdout(io.StringIO()):
            logic_run.once("said", "said once")
        logic_run.STOPPED.add(1)
        logic_run.fresh()
        self.assertEqual(({}, {}, set(), set()),
                         (logic_run.MAP_REGIONS, logic_run.OPENERS, logic_run.SAID, logic_run.STOPPED))


if __name__ == "__main__":
    unittest.main()
