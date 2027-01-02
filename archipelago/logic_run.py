"""A session's logic: its seed's worlds generated again up to the fill, then asked what each slot can reach.

Usage: python logic_run.py <the seed's .zip> <Generate.py's arguments, with the seed's number and inputs>

The worlds' rules exist only while Archipelago generates (the seed's multidata has the placements, not the rules).
Generate.py runs with the seed's number and inputs as for its spoiler log, but stops before the fill: the worlds, their
regions, rules, events and locked items are there then. What the fill and the steps after it did comes from the seed
itself (its multidata, read once): every location gets the item the seed put there (rules may look at it), the
starting inventory gets what the seed's has beyond the rebuild's (items given in or after the fill), and a received
item is collected with the classification the seed gave it (the strongest of its copies for that slot), not the one
its world gives a new copy. Each slot's locations are compared with the seed's first: one whose locations differ (an
APWorld that doesn't build the same with the same seed) gets no answers.

Then, once, the seed's own order is replayed against the rebuilt rules (self_check: its spheres; every location of one
must be reachable with the items of the spheres before it). A slot that doesn't fit is still answered; the ready line
names it with the first thing that didn't fit, and the log says so.

Then it answers on stdin / stdout, one JSON object a line. Asked:
    {"slots": [{"slot": 3, "items": [<item IDs it received>], "checked": [<its checked location IDs>]}], "maps": [3],
     "locks": {"slot": 7, "items": [<item IDs the World Locks or Lockageddon slot received: the keys found>]}}
it answers with a line of its own that starts with PREFIX:
    {"available": {"3": [<location IDs>]}, "maps": {"3": {"regions": [...], "links": [[0, 1], ...]}},
     "regions": {"3": [0, 1, 4]}, "needs": {"3": {"5": [<item IDs>]}}, "finishable": {"3": true}}
which of the slot's unchecked locations its logic reaches with those items, the keys found and its starting inventory
(`null`: no answer for that slot), for the slots in "maps" their map (see slot_map), and which of its map's regions it
reaches (their places in the map; the others are blocked for now), and for each blocked region the items still to come
of which one alone opens it ("needs": region place -> item IDs; a region without an entry: none or too many alone).
"finishable": whether the slot's goal is reached with the same items (its world's completion condition; not with what
it could still find in its own world); a slot without an answer, or whose condition fails, has no entry. Without
"locks" (or `null`) no key is collected.
Asked with "blocked" beside "slots" (every slot the chain may run through) and "locks":
    {"slots": [...], "locks": {...}, "blocked": {"slot": 3, "location": 123, "depth": 8, "most": 6, "full": false,
     "nearest": false}}
it answers with that only: {"blocked": <the check: {"slot", "location", "state", "by", "needs": [{"item", "player",
"at": [<checks>], "copies"}], "more", "enough", "note", "ref", "again"}>}, what blocks that location of that slot, the
chain followed through the checks that hold what it waits for (see Blocked; the tracker's BlockedCheck), within
BLOCKED_SECONDS (`null`: no answer for that slot). A check worked out stands in the answer once with what it waits for
("ref": its number in the answer); where the chain comes to it again it stands as that only ("again": true, its "state"
and "ref", nothing it waits for). With "full": true the chain is resolved fully: as deep as BLOCKED_DEPTH, every item
and every place named and followed ("depth" and "most" count for nothing), within BLOCKED_FULL_SECONDS. The usual
questions wait while it runs. With "nearest": true (not with "full") only the nearest way is worked out (see Nearest).
Each slot's state is built and kept as for a usual question; what is tried on top goes
into copies only.
Asked with "blocked_item" in its place, the same asked from an item (where it still lies):
    {"slots": [...], "locks": {...}, "blocked_item": {"slot": 3, "item": 456, "depth": 8, "most": 6, "full": false,
     "nearest": false}}
it answers with that only: {"blocked_item": {"item": {"item", "player", "at": [<checks>], "copies"}, "placed": n}}, item
456 that slot 3 gets as a check's chain names an item it waits for, with the checks that hold a copy of it not found yet
followed on the same way and with the same limits ("full" and "nearest" too), and how many copies of it the seed places
for that slot in all (see blocked_item; the tracker's BlockedItemFound; `null`: no answer for that slot).
A line {"stop": <the question's "id">} stops a chain while it is worked out: its answer is `null` then.
Ready: {"ready": true, "slots": [<the slots answered>], "mismatches": {"3": "<what didn't fit>"}}. Everything else it
prints is its log.

It runs as a script (`python logic_run.py <arguments>`, with PYTHONHASHSEED=0 as Generate.py ran) or forked from the
release's logic zygote (zygote.py with --serve logic_run, started with PYTHONHASHSEED=0: a fork keeps its hash seed),
which imported this module and Archipelago's worlds once and calls main() with sys.argv, the environment and the
standard streams (a Unix socket to the gateway) set; main() starts from this module's state as it was imported.
"""
import heapq
import itertools
import json
import math
import os
import queue
import sys
import threading
import time
import traceback
from collections import Counter

PREFIX = "[randogeddon-logic] "
# The most the self-check may take (the review's estimate: about one playthrough's first step); then it stops there
CHECK_SECONDS = 300
# What a multidata's item flags hold of an item's classification (progression, useful, trap)
CLASSIFICATION_FLAGS = 0b111

# Each slot's map's regions in the map's order, once its map was made
MAP_REGIONS = {}
# What was said once in the log (keys)
SAID = set()
# The numbers ("id") of the questions that are to be stopped
STOPPED = set()


class Stopped(BaseException):
    """The question worked out is to be stopped. No Exception: nothing that catches a world's failing rule takes it."""


class Built(Exception):
    """Raised at the fill: the worlds are built."""


def say(message: dict) -> None:
    """[message] on a line of its own, whatever a world printed before without a line end (the gateway takes only lines
    that start with PREFIX; at worst the log gets an empty line)."""
    sys.stderr.flush()
    sys.stdout.write("\n" + PREFIX + json.dumps(message) + "\n")
    sys.stdout.flush()


def once(key, text: str) -> None:
    """[text] in the log, the first time for [key]."""
    if key not in SAID:
        SAID.add(key)
        print(text, flush=True)


class Seed:
    """What the logic takes from the seed's multidata, read once at build time."""

    def __init__(self, decoded: dict):
        # Each slot's locations: address -> (item ID, the item's slot, its flags)
        self.locations = {int(slot): dict(placed) for slot, placed in decoded["locations"].items()}
        # Each slot's starting inventory (item IDs), as the seed has it after its fill
        self.precollected = {int(slot): list(items) for slot, items in decoded.get("precollected_items", {}).items()}
        # Each sphere: slot -> its location IDs in it; None: a multidata of before Archipelago wrote them
        self.spheres = decoded.get("spheres")
        # The games its slots play
        self.games = {slot.game for slot in decoded.get("slot_info", {}).values()}


def build(arguments: list, games: set) -> object:
    """The multiworld of a seed with [games], up to the fill."""
    sys.argv = ["Generate.py"] + arguments
    # Depends on (Archipelago 0.6.8): Generate.main() returning (args, seed) and Main.main(args, seed)
    import own_worlds
    # A zygote's fork has Archipelago's own worlds
    if "worlds" in sys.modules:
        own_worlds.add(games)
    else:
        own_worlds.use()
    from Generate import main as generate_arguments
    args, seed = generate_arguments()
    import Main
    built = {}

    def stop(multiworld, *_, **__):
        built["multiworld"] = multiworld
        raise Built()

    # Depends on (Archipelago 0.6.8): Main.main() calling the fill by the names it imported into Main, after
    # pre_fill (and the stage methods: World Locks' lock is on then): distribute_items_restrictive, or flood_items when
    # host.yaml's generator algorithm is "flood"
    Main.distribute_items_restrictive = stop
    Main.flood_items = stop
    try:
        Main.main(args, seed)
    except Built:
        pass
    if "multiworld" not in built:
        raise RuntimeError("Generate.py ended before the fill")
    return built["multiworld"]


def new_state(multiworld) -> object:
    """A state with every slot's starting inventory."""
    # Depends on (Archipelago 0.6.8): CollectionState(multiworld) collecting multiworld.precollected_items;
    # state.collect(item, prevent_sweep, location), state.stale, state.reachable_regions[player] (a set) and
    # state.update_reachable_regions(player); location.can_reach(state), region.can_reach(state)
    from BaseClasses import CollectionState
    return CollectionState(multiworld)


def make_item(world, code: int, flags: int = None):
    """
    [world]'s item [code] as its world makes it, with [flags] (the seed's classification: progression, useful, trap)
    in place of its own when given; `None`: its world has no item of that ID. A world that can't make it raises.
    """
    # Depends on (Archipelago 0.6.8): world.item_id_to_name, world.create_item(name), item.classification (an IntFlag
    # whose lowest three bits are a multidata's flags) deciding item.advancement
    name = world.item_id_to_name.get(code)
    if name is None:
        return None
    item = world.create_item(name)
    if flags is not None:
        try:
            item.classification = type(item.classification)(
                (int(item.classification) & ~CLASSIFICATION_FLAGS) | (flags & CLASSIFICATION_FLAGS))
        except (AttributeError, TypeError, ValueError):
            pass
    return item


def seed_flags(multiworld, seed: Seed) -> dict:
    """
    For each slot, the item IDs it receives in the seed with the strongest classification of their copies (a world
    may make some copies of an item progression and the rest filler: any of them counts as the progression one, as
    the game counts them; an item link's items count for each of its slots).
    """
    groups = getattr(multiworld, "groups", None) or {}
    found = {}
    for placed in seed.locations.values():
        for code, owner, flags in placed.values():
            receivers = groups[owner].get("players", ()) if owner in groups else (owner,)
            for receiver in receivers:
                items = found.setdefault(int(receiver), {})
                items[code] = items.get(code, 0) | int(flags)
    return found


def mismatch(mismatches: dict, slot: int, text: str) -> None:
    """[text] as [slot]'s mismatch, if it has none yet: one line."""
    if slot not in mismatches:
        mismatches[slot] = " ".join(text.split())[:300]


def from_seed(multiworld, seed: Seed, answered: set, mismatches: dict) -> tuple:
    """
    The rebuild completed from the seed: what the seed's starting inventories have beyond the rebuild's goes into
    them; every location gets the seed's item where the rebuild has none (only what was placed before the fill is
    there). A rebuilt starting item or pre-placed item the seed hasn't is a mismatch of its slot. The seed's items by
    (slot, address), also where the rebuild has no such location (for the self-check), and those that couldn't be made
    and are progression.
    """
    def made(owner: int, code: int, flags: int = None):
        try:
            item = make_item(multiworld.worlds[owner], code, flags)
        except Exception as error:
            once(("make", owner, code), f"Slot {owner}: its world can't make item {code} of the seed ({error!r})")
            return None
        if item is None:
            once(("make", owner, code), f"Slot {owner}: its world has no item {code} of the seed")
        return item

    for slot in multiworld.player_ids:
        rebuilt = Counter(item.code for item in multiworld.precollected_items.get(slot, []) if type(item.code) is int)
        seeds = Counter(seed.precollected.get(slot, []))
        for code in (rebuilt - seeds):
            if slot in answered:
                name = multiworld.worlds[slot].item_id_to_name.get(code, code)
                mismatch(mismatches, slot, f"its starting inventory has {name}, the seed's hasn't")
        for code in (seeds - rebuilt).elements():
            item = made(slot, code)
            if item is not None:
                multiworld.push_precollected(item)

    items = {}
    unmade = set()
    for slot, placed in seed.locations.items():
        rebuilt = {}
        if slot in multiworld.worlds:
            rebuilt = {location.address: location for location in multiworld.get_locations(slot)
                       if location.address is not None}
        for address, (code, owner, flags) in placed.items():
            location = rebuilt.get(address)
            there = location.item if location is not None else None
            if there is not None and (there.code, there.player) == (code, owner):
                items[slot, address] = there
                continue
            if there is not None and slot in answered:
                mismatch(mismatches, slot, f"{location.name} holds {there.name} in the rebuild, another item in the seed")
            item = made(owner, code, flags)
            if item is None:
                if flags & 1:
                    unmade.add((slot, address))
                continue
            items[slot, address] = item
            if location is not None and there is None:
                location.item = item
                item.location = location
    return items, unmade


def sweep(state, events: list, done: set) -> bool:
    """[events] (locked items without an address) collected into [state] as far as they are reached, again and again:
    one opens the next. Whether one was."""
    collected = False
    grew = True
    while grew:
        grew = False
        for location in events:
            if id(location) not in done and location.can_reach(state):
                state.collect(location.item, True, location)
                done.add(id(location))
                grew = collected = True
    return collected


def regions_grew(state, player: int) -> bool:
    """
    [player]'s reached regions in [state] worked out again: Archipelago tries an entrance that was closed again only
    when the player's items change, so one whose rule asks whether another region is reached (without telling
    Archipelago) stays closed when that region is reached later. Whether more are reached now.
    """
    regions = getattr(state, "reachable_regions", None)
    update = getattr(state, "update_reachable_regions", None)
    if regions is None or update is None or player not in regions:
        return False
    before = len(regions[player])
    state.stale[player] = True
    update(player)
    return len(regions[player]) > before


def settle(state, slot: int, events: list, done: set) -> None:
    """[state] with [slot]'s events as far as they are reached and its regions worked out until neither grows."""
    while True:
        swept = sweep(state, events, done)
        grew = regions_grew(state, slot)
        if not (swept or grew):
            return


def self_check(multiworld, seed: Seed, items: dict, unmade: set, answered: set, mismatches: dict,
               seconds: float = CHECK_SECONDS) -> None:
    """
    The seed's spheres replayed against the rebuilt rules, once: with one state for every slot, each location of a
    sphere must be reachable with the items of the spheres before it (and the events those reach); then its items are
    collected, as the seed has them (also where a location didn't fit, so one difference isn't counted again later).
    The last sphere may be what nothing reaches in the seed (its unreachable locations): it fits if none of it is
    reached. A slot of [answered] with a location that doesn't fit gets its first one in [mismatches]. It stops after
    [seconds] (the rest isn't checked), and where a progression item of the seed can't be made.
    """
    if seed.spheres is None:
        print("The seed's multidata has no spheres (made by an older Archipelago): the rebuild isn't checked against "
              "the seed's order", flush=True)
        return
    started = time.monotonic()
    state = new_state(multiworld)
    locations = {(location.player, location.address): location for location in multiworld.get_locations()
                 if location.address is not None}
    events = [location for location in multiworld.get_locations() if location.address is None and location.item]
    done = set()
    count = len(seed.spheres)
    for number, sphere in enumerate(seed.spheres, start=1):
        if time.monotonic() - started > seconds:
            print(f"The self-check stopped after {seconds} s at sphere {number} of {count}: the rest of the seed's order "
                  "isn't checked", flush=True)
            return
        keys = sorted((int(slot), int(address)) for slot, addresses in sphere.items() for address in addresses)
        there = [locations[key] for key in keys if key in locations]
        sweep(state, events, done)
        unreachable = [location for location in there if not location.can_reach(state)]
        if unreachable:
            # Not by the order things were collected in: every slot's regions worked out again first
            for player in multiworld.player_ids:
                while regions_grew(state, player):
                    pass
            sweep(state, events, done)
            unreachable = [location for location in unreachable if not location.can_reach(state)]
        if unreachable and not (number == count and len(unreachable) == len(there)):
            for location in unreachable:
                if location.player in answered:
                    mismatch(mismatches, location.player,
                             f"sphere {number} of {count}: {location.name} isn't reachable by the rebuilt rules with "
                             "the items of the spheres before it")
        if any(key in unmade for key in keys):
            print(f"The self-check stopped at sphere {number} of {count}: a progression item of it can't be made by "
                  "its world", flush=True)
            return
        for key in keys:
            item = items.get(key)
            if item is not None:
                state.collect(item, True, locations.get(key))
    print(f"Self-check: {count} spheres of the seed replayed in {time.monotonic() - started:.1f} s", flush=True)


class Kept:
    """An asked slot's state between its questions, with what it was made of."""
    __slots__ = ("state", "lock_slot", "items", "keys", "events")

    def __init__(self, state, lock_slot):
        self.state = state
        self.lock_slot = lock_slot
        self.items = Counter()
        self.keys = Counter()
        # Its events collected (their ids)
        self.events = set()


def covers(more: Counter, less: Counter) -> bool:
    return all(more[key] >= count for key, count in less.items())


class Logic:
    """The questions' side: each slot's state from what it received and the keys found."""

    def __init__(self, multiworld, flags: dict):
        self.multiworld = multiworld
        self.flags = flags
        self.events = {}
        self.addressed = {}
        self.kept = {}
        self.places = None

    def placed(self) -> dict:
        """
        Where each slot's items lie, listed once (the placements don't change): receiving slot -> item ID -> the
        locations with an address that hold a copy (an item link's items for each of its slots).
        """
        # Depends on (Archipelago 0.6.8): multiworld.groups (group slot -> {"players": ...}), location.item, item.player
        if self.places is None:
            groups = getattr(self.multiworld, "groups", None) or {}
            places = {}
            for location in self.multiworld.get_locations():
                item = location.item
                if location.address is None or item is None or type(item.code) is not int:
                    continue
                receivers = groups[item.player].get("players", ()) if item.player in groups else (item.player,)
                for receiver in receivers:
                    places.setdefault(int(receiver), {}).setdefault(item.code, []).append(location)
            self.places = places
        return self.places

    def events_of(self, slot: int) -> list:
        """[slot]'s events (locked items without an address), listed once."""
        if slot not in self.events:
            self.events[slot] = [location for location in self.multiworld.get_locations(slot)
                                 if location.address is None and location.item]
        return self.events[slot]

    def addressed_of(self, slot: int) -> list:
        """[slot]'s locations with an address, listed once."""
        if slot not in self.addressed:
            self.addressed[slot] = [location for location in self.multiworld.get_locations(slot)
                                    if location.address is not None]
        return self.addressed[slot]

    def collect(self, state, owner: int, codes, flags: dict) -> None:
        """Items [codes] of slot [owner]'s world into [state] (with the seed's [flags] where it has them); one its world
        can't make is left out (said once), the others are collected."""
        world = self.multiworld.worlds[owner]
        for code in codes:
            try:
                item = make_item(world, code, flags.get(code))
            except Exception as error:
                once(("collect", owner, code), f"Slot {owner} ({self.multiworld.player_name[owner]}): its world can't "
                                               f"make item {code} ({error!r}): it is left out of the logic")
                continue
            if item is None:
                once(("collect", owner, code), f"Slot {owner} ({self.multiworld.player_name[owner]}): its world has "
                                               f"no item {code}: it is left out of the logic")
                continue
            state.collect(item, True)

    def state(self, slot: int, items: list, locks: tuple = None):
        """
        [slot]'s state with the [items] it received, the keys found ([locks]: the World Locks or Lockageddon slot and the item IDs it
        received, collected through its world, which opens the worlds they lock) and its starting inventory, and its
        events as far as that reaches. Kept for its next question: one with as many of each item and key or more
        collects only what is new.
        """
        lock_slot, keys = locks if locks else (None, ())
        items, keys = Counter(items), Counter(keys)
        kept = self.kept.pop(slot, None)
        if kept is None or kept.lock_slot != lock_slot or not (covers(items, kept.items) and covers(keys, kept.keys)):
            kept = Kept(new_state(self.multiworld), lock_slot)
        if lock_slot is not None:
            self.collect(kept.state, lock_slot, (keys - kept.keys).elements(), {})
        self.collect(kept.state, slot, (items - kept.items).elements(), self.flags.get(slot, {}))
        settle(kept.state, slot, self.events_of(slot), kept.events)
        kept.items, kept.keys = items, keys
        # Kept only once it is whole: a question that failed on the way makes the next one start anew
        self.kept[slot] = kept
        return kept.state

    def available(self, slot: int, state, checked: set) -> list:
        """[slot]'s unchecked locations [state] reaches: their IDs."""
        return [location.address for location in self.addressed_of(slot)
                if location.address not in checked and location.can_reach(state)]

    def finishable(self, slot: int, state):
        """
        Whether [state] reaches [slot]'s goal: its world's completion condition, with the items it has now (not with
        what it could still find). `None`: its condition fails (said once; the slot's other answers stand).
        """
        # Depends on (Archipelago 0.6.8): multiworld.completion_condition[player](state), which is what
        # MultiWorld.has_beaten_game(state, player) evaluates
        try:
            return bool(self.multiworld.completion_condition[slot](state))
        except Exception as error:
            once(("finishable", slot), f"Slot {slot} ({self.multiworld.player_name[slot]}): whether its goal is in "
                                       f"reach can't be told: {error!r}")
            return None

    def locks(self, asked: dict):
        """The keys found of question [asked] (its "locks"): (the lock slot, its received item IDs); `None`:
        none asked, or a slot this multiworld hasn't."""
        locks = asked.get("locks")
        if not isinstance(locks, dict) or locks.get("slot") is None:
            return None
        lock_slot = int(locks["slot"])
        if lock_slot not in self.multiworld.worlds:
            once(("locks", lock_slot), f"The keys' slot {lock_slot} isn't in this multiworld: no keys are collected")
            return None
        return lock_slot, [int(item) for item in locks.get("items") or []]


def reached_regions(multiworld, slot: int, state) -> list:
    """Which of [slot]'s map's regions [state] reaches: their places in the map (see slot_map)."""
    if slot not in MAP_REGIONS:
        slot_map(multiworld, slot)
    return [at for at, region in enumerate(MAP_REGIONS[slot]) if region.can_reach(state)]


# The openers worked out: (slot, reached regions, received items) -> the answer
OPENERS = {}
# The most items named for one region (more than that is "many ways": none is named)
MOST_OPENERS = 8


def openers(multiworld, slot: int, state, received: Counter, reached: list) -> dict:
    """
    What opens each of [slot]'s map's regions that [state] doesn't reach: the progression items of its own world, still
    to come (more copies placed than [received]), of which one alone, collected, makes it reachable. Region place ->
    item IDs (sorted). A region that no single item opens, or that very many open, is left out. Where the items are
    is not said here (the tracker shows that only once it is hinted).
    """
    if slot not in MAP_REGIONS:
        slot_map(multiworld, slot)
    key = (slot, tuple(reached), tuple(sorted(received.items())))
    if key in OPENERS:
        return OPENERS[key]
    regions = MAP_REGIONS[slot]
    blocked = [at for at in range(len(regions)) if at not in set(reached)]
    result = {}
    if blocked:
        placed, sample = Counter(), {}
        # Depends on (Archipelago 0.6.8): multiworld.get_locations(), location.item, item.player, item.advancement,
        # item.code; state.copy()
        for location in multiworld.get_locations():
            item = location.item
            if item is not None and item.player == slot and item.advancement and type(item.code) is int:
                placed[item.code] += 1
                sample[item.code] = item
        for code, item in sorted(sample.items()):
            if placed[code] <= received[code]:
                continue
            trial = state.copy()
            trial.collect(item, True)
            for at in blocked:
                if regions[at].can_reach(trial):
                    result.setdefault(at, []).append(code)
        result = {at: codes for at, codes in result.items() if len(codes) <= MOST_OPENERS}
    OPENERS.clear() if len(OPENERS) > 200 else None
    OPENERS[key] = result
    return result


def slot_map(multiworld, slot: int) -> dict:
    """
    [slot]'s map as its logic has it: its regions, each with its locations' IDs (its start first, then as they are
    reached from it), and which of them connect (pairs of their indices, either way once). A region without a location
    that leads nowhere else (a dead end only rules pass through) is left out, again and again. The regions are told
    apart by themselves, not by their names: a world may name them with anything (a tuple, a number), and twice the
    same.
    """
    # Depends on (Archipelago 0.6.8): multiworld.get_regions(player), region.locations, region.exits,
    # exit.connected_region, world.origin_region_name
    world = multiworld.worlds[slot]
    regions = list(multiworld.get_regions(slot))
    number = {id(region): i for i, region in enumerate(regions)}
    names = [region.name if isinstance(region.name, str) else str(region.name) for region in regions]
    locations = [
        [location.address for location in region.locations if isinstance(location.address, int)]
        for region in regions
    ]
    neighbours = {i: set() for i in range(len(regions))}
    for i, region in enumerate(regions):
        for exit in region.exits:
            target = number.get(id(exit.connected_region))
            if target is not None and target != i:
                neighbours[i].add(target)
                neighbours[target].add(i)
    origin = getattr(world, "origin_region_name", "Menu")
    start = next((i for i, region in enumerate(regions) if region.name == origin), None)
    pruned = True
    while pruned:
        pruned = False
        for i in list(neighbours):
            if i != start and not locations[i] and len(neighbours[i]) <= 1:
                for other in neighbours.pop(i):
                    neighbours[other].discard(i)
                pruned = True

    def by_name(some) -> list:
        return sorted(some, key=lambda i: (names[i], i))

    # Its start first, then breadth first from it; what can't be reached from it after
    order = []
    seen = set()
    queue = [start] if start in neighbours else []
    while queue:
        i = queue.pop(0)
        if i in seen:
            continue
        seen.add(i)
        order.append(i)
        queue.extend(by_name(neighbours[i] - seen))
    order.extend(by_name(i for i in neighbours if i not in seen))
    index = {i: at for at, i in enumerate(order)}
    MAP_REGIONS[slot] = [regions[i] for i in order]
    links = sorted({tuple(sorted((index[a], index[b]))) for a in order for b in neighbours[a]})
    return {
        "regions": [{"name": names[i], "locations": locations[i]} for i in order],
        "links": [list(link) for link in links],
    }


# The most one answer of what blocks a check may take (seconds; the usual questions wait while it runs): what isn't
# worked out by then is said to be so
BLOCKED_SECONDS = 20
# The most checks one answer of what blocks a check has (each place in the chain counts, also a check that stands there
# again): the rest is said to be not worked out, as after its time
BLOCKED_NODES = 1000
# The deepest chain followed, whatever is asked (also resolved fully). Python's recursion: node, work and need are three
# frames a check (five before Python 3.12, where a list comprehension has a frame of its own), some 320 at 64 deep: well
# within the default limit of 1000 beside what a world's rules use, so the limit is left as it is
BLOCKED_DEPTH = 64
# The most one answer resolved fully (a question's "full": as deep as BLOCKED_DEPTH, every item and every place) may
# take (seconds; the usual questions wait while it runs, the tracker holds its own back meanwhile)
BLOCKED_FULL_SECONDS = 300
# The most checks one answer resolved fully has (counted as BLOCKED_NODES). Each check stands in it once with what it
# waits for and once more as that only for each other place that leads to it: this bounds the answer's size (some 200
# bytes of JSON a check, about 4 MB, well within the longest line the gateway reads; beyond it come only the places
# still left in the checks being worked out then, each a check not worked out), and so what the tracker turns into
# names and the web app walks. How many checks are worked out it bounds only as part of that
BLOCKED_FULL_NODES = 20000
# The most checks worked out for the nearest way only (it ends long before where there is one; a whole tree of
# BLOCKED_NODES has some 200)
NEAREST_CHECKS = 300


class OutOfTime(Exception):
    """Raised where an answer of what blocks a check has used up its time."""


def blocked_check(slot: int, address: int, state: str, by: str = None, needs: list = (), more: int = 0,
                  enough: bool = True, note: str = None, ref: int = None, again: bool = False) -> dict:
    """A check of the chain as the tracker reads it (its BlockedCheck; an item it waits for is a BlockedItem)."""
    return {"slot": slot, "location": address, "state": state, "by": by, "needs": list(needs), "more": more,
            "enough": enough, "note": note, "ref": ref, "again": again}


def checks_in(node: dict) -> int:
    """How many checks the chain from [node] has: each place it names, one that stands there again too."""
    count, left = 0, [node]
    while left:
        check = left.pop()
        count += 1
        left.extend(at for need in check["needs"] for at in need["at"])
    return count


class Blocked:
    """
    What blocks a check (a question's "blocked"): the chain from a check its slot's logic doesn't reach now to what
    would open it, across the slots. A check is CHECKED (in its slot's "checked"), REACHABLE (its slot's state reaches
    it), UNKNOWN with NO_LOGIC (no answer for its slot: not built, its locations differ, not among "slots", its rules
    fail) or else BLOCKED. For a blocked check the candidates are the items still to come that its logic counts: those
    for its slot (and, with "locks", the lock slot's keys) that lie in a location not checked yet of any slot (a slot
    not among "slots": none of its locations counts as checked), collected as a received item is (the seed's
    classification; a key as the lock slot's world makes it), progression only. Each is collected into a copy of the
    slot's state, its events swept as far as that reaches; the slots' states (built and kept as for a usual question)
    get nothing of it.
    - ANY: the candidates that alone (one copy) make it reachable.
    - If none: with every copy of every candidate it isn't reached: NEVER. Else the candidates without whose copies (all
      the others' collected) it isn't reached: ALL ("enough": whether they together reach it); none: UNCLEAR.
    At most "most" items are named (those with a copy in a check its slot reaches now first, then by name; "more": how
    many aren't), each with how many unchecked locations hold it ("copies") and at most "most" of them ("at", those its
    slot reaches now first), each followed the same way. A check already above in the chain is UNKNOWN with LOOP. A
    check worked out stands in the answer once with what it waits for, numbered ("ref", from 1, in the order they are
    done); where the chain comes to it again (also deeper than "depth") it stands there as that only ("again": its
    "state" and "ref", nothing it waits for), always after the one in full in the answer's order (each check before
    the items it waits for, those in order, each with its places in order), so following them never leads round in a
    circle. A check not worked out yet deeper than "depth" checks is UNKNOWN with DEPTH. After [seconds] (or
    [most_nodes] checks in the answer, each place counted, one that stands again too) every check not worked out yet is
    UNKNOWN with TIME. LOOP, DEPTH and TIME have no "ref" and never stand again.
    Asked with "full": true, it is resolved fully: as deep as BLOCKED_DEPTH, every item named and every place followed
    ("more" 0), within BLOCKED_FULL_SECONDS and BLOCKED_FULL_NODES; else within BLOCKED_SECONDS and BLOCKED_NODES
    ([seconds] and [most_nodes] in their place where given).
    The question is [asked]'s [key]: "blocked" (a check), or "blocked_item" (an item, see blocked_item; its "depth",
    "most" and "full" alike).
    """

    def __init__(self, logic: Logic, answered: set, asked: dict, seconds: float = None, most_nodes: int = None,
                 key: str = "blocked"):
        question = asked[key]
        self.number = asked.get("id")
        self.logic = logic
        self.answered = answered
        self.entries = {int(entry["slot"]): entry for entry in asked.get("slots", [])}
        self.checked = {slot: {int(address) for address in entry.get("checked", [])}
                        for slot, entry in self.entries.items()}
        self.locks = logic.locks(asked)
        self.lock_slot = self.locks[0] if self.locks else None
        self.full = bool(question.get("full", False))
        self.depth = BLOCKED_DEPTH if self.full else min(max(int(question.get("depth", 8)), 1), BLOCKED_DEPTH)
        # How many items one check names, and how many places of one item are followed; None: all
        self.most = None if self.full else max(int(question.get("most", 6)), 1)
        if seconds is None:
            seconds = BLOCKED_FULL_SECONDS if self.full else BLOCKED_SECONDS
        self.until = time.monotonic() + seconds
        # How many more checks the answer may have
        if most_nodes is None:
            most_nodes = BLOCKED_FULL_NODES if self.full else BLOCKED_NODES
        self.left = most_nodes
        # Each slot's state now with its events collected (their ids); None: no answer for it
        self.bases = {}
        self.located = {}
        self.reached = {}
        self.made = {}
        self.candidates_of = {}
        # The checks worked out: (slot, address) -> its node in full (with its "ref": how many were worked out before
        # it, and one)
        self.worked = {}

    def time_is_up(self) -> bool:
        """Whether its time is over; raises Stopped once it is to be stopped."""
        if self.number in STOPPED:
            raise Stopped()
        return time.monotonic() > self.until

    def base(self, slot: int):
        """
        [slot]'s state now and its events collected (their ids), as a usual question builds and keeps it; `None`: the
        logic has no answer for it.
        """
        if slot not in self.bases:
            found = None
            if slot in self.answered and slot in self.entries:
                try:
                    state = self.logic.state(slot, self.entries[slot].get("items", []), self.locks)
                    found = state, set(self.logic.kept[slot].events)
                except Exception as error:
                    once(("blocked", slot), f"Slot {slot} ({self.logic.multiworld.player_name[slot]}): what blocks "
                                            f"its checks can't be told: {error!r}")
            self.bases[slot] = found
        return self.bases[slot]

    def location(self, slot: int, address: int):
        """[slot]'s location [address]; `None`: it has none of that ID."""
        if slot not in self.located:
            self.located[slot] = {location.address: location for location in self.logic.addressed_of(slot)}
        return self.located[slot].get(address)

    def reachable_now(self, location) -> bool:
        """Whether [location]'s slot reaches it now (not where the logic has no answer for its slot, or its rule
        fails)."""
        key = (location.player, location.address)
        if key not in self.reached:
            if location.player not in self.bases and self.time_is_up():
                return False  # no slot's state is built once the time is up
            base = self.base(location.player)
            try:
                self.reached[key] = base is not None and bool(location.can_reach(base[0]))
            except Exception:
                self.reached[key] = False
        return self.reached[key]

    def item(self, slot: int, receiver: int, code: int):
        """
        Item [code] for [receiver] as [slot]'s state collects it: its own with the seed's classification, a key (the
        lock slot's) as its world makes it; `None`: its world can't make it.
        """
        key = (receiver, code, receiver != slot)
        if key not in self.made:
            flags = self.logic.flags.get(slot, {}).get(code) if receiver == slot else None
            try:
                self.made[key] = make_item(self.logic.multiworld.worlds[receiver], code, flags)
            except Exception:
                self.made[key] = None
        return self.made[key]

    def candidates(self, slot: int) -> dict:
        """The items still to come that [slot]'s logic counts: (receiving slot, item ID) -> the locations not checked
        yet that hold a copy."""
        if slot not in self.candidates_of:
            found = {}
            placed = self.logic.placed()
            receivers = [slot] + ([self.lock_slot] if self.lock_slot not in (None, slot) else [])
            for receiver in receivers:
                for code, locations in placed.get(receiver, {}).items():
                    unchecked = [location for location in locations
                                 if location.address not in self.checked.get(location.player, ())]
                    item = self.item(slot, receiver, code) if unchecked else None
                    if item is not None and getattr(item, "advancement", False):
                        found[receiver, code] = unchecked
            self.candidates_of[slot] = found
        return self.candidates_of[slot]

    def opens(self, slot: int, base: tuple, location, pairs: dict) -> bool:
        """Whether a copy of [slot]'s state now ([base]) with [pairs] ((receiving slot, item ID) -> how many copies)
        collected, and its events swept as far as that reaches, reaches [location]."""
        if self.time_is_up():
            raise OutOfTime()
        state = base[0].copy()
        for (receiver, code), count in pairs.items():
            item = self.item(slot, receiver, code)
            for _ in range(count):
                state.collect(item, True)
        settle(state, slot, self.logic.events_of(slot), set(base[1]))
        return bool(location.can_reach(state))

    @staticmethod
    def each_of(pairs: list, holds) -> list:
        """
        Those of [pairs] for which [holds] alone, in their order. Asked by halves: an item more never closes anything,
        so where a group doesn't hold none of it does (a few states instead of one for each candidate).
        """
        found, left = [], [pairs] if pairs else []
        while left:
            some = left.pop()
            if not holds(some):
                continue
            if len(some) == 1:
                found += some
            else:
                left += [some[len(some) // 2:], some[:len(some) // 2]]
        return found

    def leaf(self, slot: int, address: int, note: str) -> dict:
        self.left -= 1
        return blocked_check(slot, address, "UNKNOWN", note=note)

    def node(self, slot: int, address: int, path: tuple = ()) -> dict:
        """The check [address] of [slot] below the checks [path] in the chain (see Blocked)."""
        key = (slot, address)
        if key in path:
            return self.leaf(slot, address, "LOOP")
        if key in self.worked:
            # Worked out before (not above: done): it stands there in full, here as that only, also beyond the depth and
            # once the time is up
            self.left -= 1
            worked = self.worked[key]
            return blocked_check(slot, address, worked["state"], ref=worked["ref"], again=True)
        if len(path) >= self.depth:
            return self.leaf(slot, address, "DEPTH")
        if self.left <= 0 or self.time_is_up():
            return self.leaf(slot, address, "TIME")
        self.left -= 1
        try:
            node = self.work(slot, address, path + (key,))
        except OutOfTime:
            # Raised before its items are followed: no check below it was worked out, none stands again for nothing
            return blocked_check(slot, address, "UNKNOWN", note="TIME")
        node["ref"] = len(self.worked) + 1
        self.worked[key] = node
        return node

    def work(self, slot: int, address: int, path: tuple) -> dict:
        """The check [address] of [slot] worked out, its chain followed ([path]: the checks above it and itself)."""
        node, named = self.waits(slot, address)
        # Every one of them where resolved fully (most None)
        node["needs"] = [self.need(receiver, code, places, path) for receiver, code, places in named[:self.most]]
        node["more"] = len(named) - len(node["needs"])
        return node

    def waits(self, slot: int, address: int) -> tuple:
        """The check [address] of [slot] without its chain, and every item it waits for in the order they are named:
        (receiving slot, item ID, the locations not checked yet that hold a copy)."""
        if address in self.checked.get(slot, ()):
            return blocked_check(slot, address, "CHECKED"), []
        base = self.base(slot)
        location = self.location(slot, address) if base is not None else None
        if location is None:
            return blocked_check(slot, address, "UNKNOWN", note="NO_LOGIC"), []
        try:
            if location.can_reach(base[0]):
                return blocked_check(slot, address, "REACHABLE"), []
            candidates = self.candidates(slot)
            pairs = sorted(candidates)
            every = {pair: len(places) for pair, places in candidates.items()}
            if not self.opens(slot, base, location, every):
                return blocked_check(slot, address, "BLOCKED", by="NEVER"), []
            by, enough = "ANY", True
            named = self.each_of(pairs, lambda some: self.opens(slot, base, location, dict.fromkeys(some, 1)))
            if not named:
                named = self.each_of(pairs, lambda some: not self.opens(
                    slot, base, location, {pair: count for pair, count in every.items() if pair not in some}))
                if not named:
                    return blocked_check(slot, address, "BLOCKED", by="UNCLEAR"), []
                by = "ALL"
                enough = self.opens(slot, base, location, {pair: every[pair] for pair in named})
        except OutOfTime:
            raise
        except Exception as error:
            once(("blocked", slot, "rules"), f"Slot {slot} ({self.logic.multiworld.player_name[slot]}): what blocks "
                                             f"its checks can't be told: {error!r}")
            return blocked_check(slot, address, "UNKNOWN", note="NO_LOGIC"), []
        world = self.logic.multiworld.worlds

        def name(pair) -> str:
            return str(world[pair[0]].item_id_to_name.get(pair[1], ""))

        named.sort(key=lambda pair: (not any(map(self.reachable_now, candidates[pair])), name(pair), pair))
        return (blocked_check(slot, address, "BLOCKED", by=by, enough=enough),
                [(receiver, code, candidates[receiver, code]) for receiver, code in named])

    def need(self, receiver: int, code: int, places: list, path: tuple) -> dict:
        """
        Item [code] of [receiver] in the chain (the tracker's BlockedItem): the locations not checked yet that hold a
        copy ([places]), "most" of them followed below the checks [path] (those their slot reaches now first; every one
        where resolved fully), and how many there are.
        """
        at = [self.node(place.player, place.address, path) for place in self.followed(places)]
        return {"item": code, "player": receiver, "at": at, "copies": len(places)}

    def followed(self, places: list) -> list:
        """Those of [places] that are followed: "most", the ones their slot reaches now first."""
        places = sorted(places, key=lambda place: (not self.reachable_now(place), place.player, place.address))
        return places[:self.most]

    def check(self, slot: int, address: int) -> dict:
        """The answer about the check [address] of [slot]."""
        return self.node(slot, address)

    def lies(self, slot: int, code: int, places: list) -> dict:
        """The answer about item [code] of [slot], whose copies lie in [places]."""
        # Not a check: no check's key is like it, so none of the chain below counts as a loop back to it
        return self.need(slot, code, places, (("item", slot, code),))

    def count(self) -> int:
        """How many checks were worked out."""
        return len(self.worked)


class Nearest(Blocked):
    """
    The same question asked with "nearest": true: only the nearest way, what the panel shows without "show every way".
    Of a check that any one item opens, the item the fewest items away is followed; of one that needs all of them, each;
    of an item, its nearest place. A reachable check is 0 items away, an item one more than its nearest place, a check
    that needs several as many as they together. "most" counts as in Blocked, "depth" doesn't.

    The checks are worked out from the one asked about on, each counted as one item away until it is: always the ones on
    the way that is nearest by then, until all of it is worked out. So the first whole way is the nearest one.

    In the answer what is followed stands first. A place not followed is UNKNOWN with SKIPPED, an item not followed has
    no places. Out of time (or of checks, NEAREST_CHECKS) it is the nearest whole way found by then, if any, and what is
    not followed is counted only ("more", "copies"): a nearer one may be among it.
    """

    def __init__(self, logic: Logic, answered: set, asked: dict, seconds: float = None, most_nodes: int = None,
                 key: str = "blocked"):
        super().__init__(logic, answered, asked, seconds, NEAREST_CHECKS if most_nodes is None else most_nodes, key)
        # The checks some worked out check waits for: (slot, address) -> whether its slot reaches it now
        self.met = {}
        # Those of them not reached now and not worked out yet, in the order they were met
        self.unopened = {}
        # The checks worked out: (slot, address) -> (its node without its items, the items named: (receiving slot, item
        # ID, the keys of the places followed, copies), how many items more)
        self.opened = {}
        # (slot, address) -> which items of which checks it holds: [(the check's key, the item's place in its list)]
        self.above = {}
        self.cut = False

    def check(self, slot: int, address: int) -> dict:
        root = slot, address
        return self.told(root, self.search(root), ())

    def lies(self, slot: int, code: int, places: list) -> dict:
        root = "item", slot, code
        if not places:
            return {"item": code, "player": slot, "at": [], "copies": 0}
        self.keep(root, {"by": "ANY"}, [(slot, code, places)])
        ways = self.search(root)
        need, place = self.shown(root, ways)[0]
        return self.told_need(need, place, ways, (root,))

    def count(self) -> int:
        return sum(1 for key in self.opened if key[0] != "item")

    def keep(self, key: tuple, node: dict, named: list) -> None:
        """The check [key] is worked out: [node], waiting for [named] (as waits has them)."""
        needs = []
        # First: it may wait for an item that lies in itself
        self.opened[key] = node, needs, len(named) - len(named[:self.most])
        for receiver, code, places in named[:self.most]:
            keys = []
            for place in self.followed(places):
                at = place.player, place.address
                keys.append(at)
                self.above.setdefault(at, []).append((key, len(needs)))
                if at not in self.met:
                    self.met[at] = self.reachable_now(place)
                    if not self.met[at] and at not in self.opened:
                        self.unopened[at] = True
            needs.append((receiver, code, keys, len(places)))

    def search(self, root: tuple) -> dict:
        """The checks from [root] on worked out until the way shown is; how many items away each is (see ways)."""
        while True:
            ways = self.ways()
            now = self.missing(root, ways)
            if not now:
                return ways
            # The ways are worked out anew each time: with many checks a few more at once, in the order they were met
            more = len(self.opened) // 8 - len(now)
            if more > 0:
                now += [key for key in itertools.islice(self.unopened, more + len(now)) if key not in now][:more]
            for key in now:
                if self.left <= 0 or self.time_is_up():
                    return self.stopped(root, ways)
                self.left -= 1
                try:
                    node, named = self.waits(*key)
                except OutOfTime:
                    return self.stopped(root, ways)
                self.unopened.pop(key, None)
                self.keep(key, node, named)

    def stopped(self, root: tuple, ways: dict) -> dict:
        """Out of time: the ways through what is worked out where one leads to [root], else as they looked ([ways])."""
        self.cut = True
        whole = self.ways(hopeful=False)
        return whole if root in whole else ways

    def ways(self, hopeful: bool = True) -> dict:
        """
        How many items away each check is, by the fewest first (so a circle leads nowhere); left out: no way to it. One
        not worked out yet counts as one item away ([hopeful]) or as none that leads anywhere.
        """
        found, had, sums = {}, set(), {}
        near = [(0, at, key) for at, (key, reached) in enumerate(self.met.items()) if reached]
        if hopeful:
            near += [(1, at, key) for at, key in enumerate(self.unopened, len(self.met))]
        heapq.heapify(near)
        pushed = len(self.met) * 2
        while near:
            items, _, key = heapq.heappop(near)
            if key in found:
                continue
            found[key] = items
            for parent, at in self.above.get(key, ()):
                if (parent, at) in had:
                    continue  # a nearer place holds that item
                had.add((parent, at))
                node, needs, more = self.opened[parent]
                total = items + 1
                if node["by"] == "ALL":
                    count, before = sums.get(parent, (0, more))
                    count, total = sums[parent] = count + 1, before + total
                    if count < len(needs):
                        continue
                if parent not in found:
                    pushed += 1
                    heapq.heappush(near, (total, pushed, parent))
        return found

    def shown(self, key: tuple, ways: dict) -> list:
        """The items of the check [key] that are followed, each with its nearest place's key: the nearest one where any
        opens it, else all; the first where no way leads to one."""
        node, needs, _ = self.opened[key]

        def items(at) -> float:
            return ways.get(at, math.inf)

        each = [(need, min(need[2], key=items)) for need in needs]
        return [min(each, key=lambda one: items(one[1]))] if each and node["by"] == "ANY" else each

    def missing(self, root: tuple, ways: dict) -> list:
        """The checks on the way shown from [root] on that aren't worked out yet."""
        found, seen, left = [], {root}, [root]
        while left:
            key = left.pop()
            if key not in self.opened:
                found.append(key)
                continue
            for _, at in self.shown(key, ways):
                if at not in seen and not self.met[at]:
                    seen.add(at)
                    left.append(at)
        return found

    def told(self, key: tuple, ways: dict, path: tuple) -> dict:
        """The check [key] below the checks [path] in the answer."""
        if key in path:
            return blocked_check(*key, "UNKNOWN", note="LOOP")
        if key in self.worked:
            worked = self.worked[key]
            return blocked_check(*key, worked["state"], ref=worked["ref"], again=True)
        if len(path) >= BLOCKED_DEPTH:
            return blocked_check(*key, "UNKNOWN", note="DEPTH")
        if self.met.get(key):
            node = blocked_check(*key, "REACHABLE")
        elif key not in self.opened:
            return blocked_check(*key, "UNKNOWN", note="TIME")
        else:
            node, needs, more = self.opened[key]
            shown = self.shown(key, ways)
            node["needs"] = [self.told_need(need, place, ways, path + (key,)) for need, place in shown]
            others = [need for need in needs if all(need is not one for one, _ in shown)]
            if self.cut:
                more += len(others)
            else:
                node["needs"] += [{"item": code, "player": receiver, "at": [], "copies": copies}
                                  for receiver, code, _, copies in others]
            node["more"] = more
        node["ref"] = len(self.worked) + 1
        self.worked[key] = node
        return node

    def told_need(self, need: tuple, place: tuple, ways: dict, path: tuple) -> dict:
        """The item [need] below the checks [path] in the answer, its place [place] followed."""
        receiver, code, keys, copies = need
        at = [self.told(place, ways, path)]
        if not self.cut:
            at += [blocked_check(*key, "UNKNOWN", note="SKIPPED") for key in keys if key != place]
        return {"item": code, "player": receiver, "at": at, "copies": copies}


def blocked_work(logic: Logic, answered: set, asked: dict, seconds: float, key: str) -> Blocked:
    """What works question [asked]'s [key] out: the nearest way only, unless it is to be resolved fully."""
    question = asked[key]
    kind = Nearest if question.get("nearest") and not question.get("full") else Blocked
    return kind(logic, answered, asked, seconds, key=key)


def resolved(work: Blocked) -> str:
    """How [work]'s question was asked, for the log."""
    return ", resolved fully" if work.full else ", the nearest way" if isinstance(work, Nearest) else ""


def blocked(logic: Logic, answered: set, asked: dict, seconds: float = None):
    """The answer to question [asked]'s "blocked" (see Blocked; [seconds]: its time, else by the question); `None`: its
    slot has no answer (not built, its locations differ)."""
    question = asked["blocked"]
    slot = int(question["slot"])
    if slot not in answered:
        return None
    started = time.monotonic()
    work = blocked_work(logic, answered, asked, seconds, "blocked")
    found = work.check(slot, int(question["location"]))
    print(f"What blocks a check of slot {slot}{resolved(work)}: {work.count()} checks worked out, "
          f"{checks_in(found)} in the answer, in {time.monotonic() - started:.1f} s", flush=True)
    return found


def blocked_item(logic: Logic, answered: set, asked: dict, seconds: float = None):
    """
    The answer to question [asked]'s "blocked_item": where item "item" that slot "slot" gets still lies and what blocks
    those checks, as a check's chain names an item it waits for (Blocked.need), the item as the chain's top: the
    locations of any slot not checked yet that hold a copy of it for that slot (an item link's for each of its slots;
    any classification), "most" of them, each followed as in Blocked. "depth" counts as for a check asked about, the
    item standing where that check stands: its copies' checks are one deep, so the same "depth" shows below them what a
    check's chain shows below its item. "placed": how many locations hold a copy for that slot in all, checked or not
    (its starting inventory isn't placed); 0: none in this seed. "full" as for a check. [seconds]: its time, else by the
    question. `None`: its slot has no answer (not built, its locations differ).
    """
    question = asked["blocked_item"]
    slot, code = int(question["slot"]), int(question["item"])
    if slot not in answered:
        return None
    started = time.monotonic()
    work = blocked_work(logic, answered, asked, seconds, "blocked_item")
    every = logic.placed().get(slot, {}).get(code, [])
    places = [place for place in every if place.address not in work.checked.get(place.player, ())]
    found = {"item": work.lies(slot, code, places), "placed": len(every)}
    print(f"Where an item of slot {slot} lies{resolved(work)}: {work.count()} checks worked out, "
          f"{sum(map(checks_in, found['item']['at']))} in the answer, in {time.monotonic() - started:.1f} s",
          flush=True)
    return found


def prepare(multiworld, seed: Seed) -> tuple:
    """The built [multiworld] checked against and completed from [seed]: the slots answered, their mismatches (see
    self_check) and the seed's classifications (seed_flags)."""
    answered = set()
    for slot in multiworld.player_ids:
        built = {location.address for location in multiworld.get_locations(slot) if location.address is not None}
        expected = set(seed.locations.get(slot, {}))
        if built == expected:
            answered.add(slot)
        else:
            print(f"Slot {slot} ({multiworld.player_name[slot]}): its locations differ from the seed's "
                  f"({len(built)} built, {len(expected)} in the seed): no answers for it", flush=True)
    mismatches = {}
    items, unmade = from_seed(multiworld, seed, answered, mismatches)
    self_check(multiworld, seed, items, unmade, answered, mismatches)
    for slot, line in sorted(mismatches.items()):
        print(f"Slot {slot} ({multiworld.player_name[slot]}): its rebuild doesn't fit the seed ({line}): its available "
              "checks and map may be wrong", flush=True)
    return answered, mismatches, seed_flags(multiworld, seed)


def fresh() -> None:
    """This module's state as it was imported: what one run worked out (the maps' regions, the openers, what it said
    once) is never another's. A run as a script starts so; a fork of the zygote starts from what the zygote left, which
    is that too, unless something there ran a question before it forked."""
    MAP_REGIONS.clear()
    OPENERS.clear()
    SAID.clear()
    STOPPED.clear()


def questions():
    """The questions' lines of the standard input, until it ends. A thread reads them, so a stop is heard while an
    answer is worked out."""
    lines = queue.SimpleQueue()

    def read() -> None:
        try:
            for line in sys.stdin:
                if line.startswith('{"stop"'):
                    STOPPED.add(json.loads(line)["stop"])
                else:
                    lines.put(line)
        finally:
            lines.put(None)

    threading.Thread(target=read, daemon=True).start()
    return iter(lines.get, None)


def main() -> None:
    """The logic with the arguments in sys.argv: run as a script, or in a fork of zygote.py (which sets sys.argv, the
    environment and the standard streams first)."""
    fresh()
    seed_file, arguments = sys.argv[1], sys.argv[2:]
    sys.path.insert(0, os.getcwd())
    started = time.time()
    from seed_info import loads, multidata_bytes, unpacked
    # Read as MultiServer reads it
    seed = Seed(loads(unpacked(multidata_bytes(seed_file))))
    multiworld = build(arguments, seed.games)
    answered, mismatches, flags = prepare(multiworld, seed)
    del seed
    logic = Logic(multiworld, flags)
    print(f"Built in {time.time() - started:.1f} s: {len(answered)} of {len(multiworld.player_ids)} slots answered",
          flush=True)
    say({"ready": True, "slots": sorted(answered),
         "mismatches": {str(slot): line for slot, line in sorted(mismatches.items())}})
    failing = set()
    for line in questions():
        if not line.strip():
            continue
        try:
            asked = json.loads(line)
            if isinstance(asked.get("blocked"), dict):
                # What blocks a check: that answer only
                say({"blocked": blocked(logic, answered, asked)})
                continue
            if isinstance(asked.get("blocked_item"), dict):
                # Where an item lies: that answer only
                say({"blocked_item": blocked_item(logic, answered, asked)})
                continue
            locks = logic.locks(asked)
            answers = {}
            reached = {}
            needs = {}
            finishable = {}
            for entry in asked.get("slots", []):
                slot = int(entry["slot"])
                answers[str(slot)] = None
                if slot not in answered:
                    continue
                try:  # a world whose rules fail gets no answer; the other slots are answered either way
                    state = logic.state(slot, entry.get("items", []), locks)
                    answers[str(slot)] = logic.available(slot, state, set(entry.get("checked", [])))
                    # Whether its goal is in reach; a condition that fails leaves it out (said once)
                    goal = logic.finishable(slot, state)
                    if goal is not None:
                        finishable[str(slot)] = goal
                    try:  # its map's regions too; without them nothing on its map is marked
                        reached[str(slot)] = reached_regions(multiworld, slot, state)
                        try:  # what opens the blocked ones; without it they are said to be unknown
                            found = openers(multiworld, slot, state, Counter(entry.get("items", [])), reached[str(slot)])
                            needs[str(slot)] = {str(at): codes for at, codes in found.items()}
                        except Exception as error:
                            if ("needs", slot) not in failing:
                                failing.add(("needs", slot))
                                print(f"Slot {slot} ({multiworld.player_name[slot]}): what opens its blocked regions "
                                      f"can't be told: {error!r}", flush=True)
                    except Exception as error:
                        if ("regions", slot) not in failing:
                            failing.add(("regions", slot))
                            print(f"Slot {slot} ({multiworld.player_name[slot]}): which regions it reaches can't be "
                                  f"told: {error!r}", flush=True)
                except Exception as error:
                    if slot not in failing:  # said once, with where it failed
                        failing.add(slot)
                        print(f"Slot {slot} ({multiworld.player_name[slot]}, {multiworld.game[slot]}): its logic can't be "
                              f"asked, no answers for it: {error!r}", flush=True)
                        print(traceback.format_exc(limit=-5), flush=True)
            maps = {}
            for slot in map(int, asked.get("maps", [])):
                if slot not in answered:
                    continue
                try:  # a map that can't be made is left out: the available checks are answered either way
                    maps[str(slot)] = slot_map(multiworld, slot)
                except Exception as error:
                    print(f"No map for slot {slot} ({multiworld.player_name[slot]}): {error!r}", flush=True)
            say({"available": answers, "maps": maps, "regions": reached, "needs": needs, "finishable": finishable})
        except Stopped:
            print("Stopped: what blocks it isn't worked out any further", flush=True)
            say({"blocked": None, "blocked_item": None})
        except Exception as error:  # an answer for every question, also when one fails
            print(f"Could not answer: {error!r}", flush=True)
            say({"error": str(error)[:300]})


if __name__ == "__main__":
    main()
