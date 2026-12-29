"""
Lockageddon: some worlds of the multiworld start locked and open once a key is found in another world.

Add one slot of this game to the session (the slot is called Lockageddon) and list the slot names of the worlds that
start locked. Where World Locks takes a filler out of the other worlds for every key, Lockageddon keeps the pool even
on its own: for every key the slot has one location, in a region only that key opens, and the item of that location is
an ordinary item of the pool. Nobody plays the slot: when a key is found, the game server checks its location itself
(the tracker has the gateway send `/send_location`), which hands the item out.

A world can have several keys: any one of them opens it. A SyncLock is a group of worlds that one key opens together
(its several keys each open all of them). Nothing in a locked world is reachable for the generator without one of its
keys: every location and exit of the world's starting region gets that rule, so the fill places the keys in worlds that
can be played before them and the seed stays completable (including chains: a key in a world locked by another key).

Item names in Archipelago's tables can't depend on the seed, so the keys are numbered ("Lockageddon Key 3"), and a
fixed table gives a game its own word ("Boat 3" for a key to a The Wind Waker world, KEY_WORDS, the same table as the
tracker's `KeyNames`); which worlds a key opens, and which location it hands out, is in the slot data.
"""
from dataclasses import dataclass
from typing import Any, ClassVar, Mapping

from BaseClasses import CollectionState, Item, ItemClassification, Location, MultiWorld, Region, Tutorial
from Options import OptionDict, OptionError, OptionList, OptionSet, PerGameCommonOptions, Range, Toggle
from worlds.AutoWorld import WebWorld, World
from worlds.generic.Rules import add_rule

GAME = "Lockageddon"
MAX_KEYS = 128
KEY_ITEM_BASE = 7_500_000
KEY_LOCATION_BASE = 7_600_000
KEY_NAMES = [f"Lockageddon Key {n}" for n in range(1, MAX_KEYS + 1)]
# A game's own word for its keys (the tracker's state/key_names.ex has the same table): a key to the worlds of one such
# game is named "<word> <n>" instead of "Lockageddon Key <n>". Each further word is the owner's to give.
KEY_WORDS = {"The Wind Waker": "Boat"}
WORD_ITEM_STEP = 1000
LOCATION_NAMES = [f"Key Location {n}" for n in range(1, MAX_KEYS + 1)]
FILLER = "Lockageddon Dust"
MAX_KEYS_A_WORLD = 16


class LockedWorlds(OptionSet):
    """Slot names (the `name:` of their YAML) of the worlds that start locked, each with keys of its own."""
    display_name = "Locked Worlds"


class SyncLocks(OptionList):
    """Groups of slot names that one key opens together, e.g. [["Alice-Celeste", "Bob-Yacht"]]. Each group has at
    least two worlds, and a world is in at most one group and is not also in Locked Worlds."""
    display_name = "SyncLocks"


class KeysMin(Range):
    """The fewest keys a locked world (or SyncLock) gets: any one of them opens it."""
    display_name = "Keys Per World, Least"
    range_start = 1
    range_end = MAX_KEYS_A_WORLD
    default = 1


class KeysMax(Range):
    """The most keys a locked world gets: its number is picked by chance between the least and this, per world."""
    display_name = "Keys Per World, Most"
    range_start = 1
    range_end = MAX_KEYS_A_WORLD
    default = 1


class KeysPerSlot(OptionDict):
    """Per slot name, its own number of keys: `3` or a range `1-3` picked by chance. Replaces Keys Per World for that
    world (for a SyncLock, name one of its worlds)."""
    display_name = "Keys Per Slot"
    default = {}


class EarlyKeys(Toggle):
    """Place the keys in the first sphere (somewhere reachable from the start), so locked worlds open early in the
    session instead of whenever the logic happens to need them."""
    display_name = "Early Keys"


@dataclass
class LockageddonOptions(PerGameCommonOptions):
    # progression_balancing and accessibility come with PerGameCommonOptions
    locked_worlds: LockedWorlds
    sync_locks: SyncLocks
    keys_min: KeysMin
    keys_max: KeysMax
    keys_per_slot: KeysPerSlot
    early_keys: EarlyKeys


class LockageddonItem(Item):
    game = GAME


class LockageddonWeb(WebWorld):
    tutorials = [Tutorial(
        "Setup Guide", "How to lock worlds behind keys.", "English", "setup_en.md", "setup/en", ["Motzkiste"],
    )]


def key_name(index: int, games: list[str]) -> str:
    """The item name of the key at [index] (0-based) for worlds of these games: their word when they share one."""
    words = {KEY_WORDS.get(game) for game in games}
    word = words.pop() if len(words) == 1 else None
    return f"{word} {index + 1}" if word else KEY_NAMES[index]


def parse_keys(value: Any, who: str) -> tuple[int, int]:
    """A Keys Per Slot value, `3` or `1-3`, as (least, most)."""
    text = str(value).strip()
    try:
        low, _, high = text.partition("-")
        least, most = int(low), int(high or low)
    except ValueError:
        raise OptionError(f"keys_per_slot: '{text}' for {who} is not a number or a range like 1-3") from None
    if not 1 <= least <= most <= MAX_KEYS_A_WORLD:
        raise OptionError(f"keys_per_slot: '{text}' for {who} must be between 1 and {MAX_KEYS_A_WORLD}, "
                          "the least not above the most")
    return least, most


class LockageddonWorld(World):
    """Worlds that start locked and open when a key is found somewhere in the multiworld; every key has a location."""
    game = GAME
    web = LockageddonWeb()
    options_dataclass = LockageddonOptions
    options: LockageddonOptions
    topology_present = False

    item_name_to_id: ClassVar[dict[str, int]] = {
        name: KEY_ITEM_BASE + i for i, name in enumerate(KEY_NAMES)
    } | {FILLER: KEY_ITEM_BASE + MAX_KEYS} | {
        f"{word} {n}": KEY_ITEM_BASE + WORD_ITEM_STEP * (w + 1) + n - 1
        for w, word in enumerate(sorted(set(KEY_WORDS.values()))) for n in range(1, MAX_KEYS + 1)
    }
    location_name_to_id: ClassVar[dict[str, int]] = {
        name: KEY_LOCATION_BASE + i for i, name in enumerate(LOCATION_NAMES)
    }

    def generate_early(self) -> None:
        lock_slots = self.multiworld.get_game_players(GAME)
        if len(lock_slots) > 1:
            # Their keys would have the same names: which world a key opens couldn't be told
            raise OptionError(f"{self.player_name}: a multiworld can have only one Lockageddon slot, this one has "
                              f"{len(lock_slots)}")
        names = {self.multiworld.player_name[p]: p for p in self.multiworld.player_ids}
        singles = sorted(self.options.locked_worlds.value)
        groups = [sorted(str(n) for n in group) for group in self.options.sync_locks.value]
        for group in groups:
            if len(group) < 2:
                raise OptionError(f"{self.player_name}: a SyncLock needs at least two worlds, got "
                                  f"{', '.join(group) or 'none'}")
        in_groups = [name for group in groups for name in group]
        locked = singles + in_groups
        for name in set(locked):
            if locked.count(name) > 1:
                raise OptionError(f"{self.player_name}: {name} is locked more than once (Locked Worlds and SyncLocks "
                                  "name each world at most once)")
        unknown = [name for name in locked if name not in names]
        if unknown:
            raise OptionError(f"{self.player_name}: locked worlds contain unknown slots: {', '.join(unknown)}")
        if any(self.multiworld.worlds[names[n]].game == GAME for n in locked):
            raise OptionError(f"{self.player_name}: a Lockageddon slot can't be locked itself")
        if self.options.keys_min.value > self.options.keys_max.value:
            raise OptionError(f"{self.player_name}: keys_min ({self.options.keys_min.value}) is above keys_max "
                              f"({self.options.keys_max.value})")
        open_worlds = [n for n, p in names.items() if n not in locked and self.multiworld.worlds[p].game != GAME]
        if locked and not open_worlds:
            # The keys need a world that can be played before them
            raise OptionError(f"{self.player_name}: every other world is locked, so no key could ever be found: at "
                              "least one world must stay open")
        # One unit per key set: a single world, or a SyncLock's worlds
        units = sorted([[n] for n in singles] + groups)
        ranges = {}
        for name, value in self.options.keys_per_slot.value.items():
            if name not in locked:
                raise OptionError(f"{self.player_name}: keys_per_slot names {name}, which is not a locked world")
            ranges[name] = parse_keys(value, name)
        default = (self.options.keys_min.value, self.options.keys_max.value)
        # key name -> the slot names and players it opens
        self.locks: dict[str, list[tuple[str, int]]] = {}
        # key name -> its location's name
        self.key_locations: dict[str, str] = {}
        index = 0
        for unit in units:
            given = [name for name in unit if name in ranges]
            if len(given) > 1:
                raise OptionError(f"{self.player_name}: keys_per_slot names {len(given)} worlds of the SyncLock "
                                  f"{', '.join(unit)}; name one of them")
            least, most = ranges[given[0]] if given else default
            for _ in range(self.random.randint(least, most)):
                if index >= MAX_KEYS:
                    raise OptionError(f"{self.player_name}: at most {MAX_KEYS} keys in all; lock fewer worlds or "
                                      "give them fewer keys")
                key = key_name(index, [self.multiworld.worlds[names[name]].game for name in unit])
                self.locks[key] = [(name, names[name]) for name in unit]
                self.key_locations[key] = LOCATION_NAMES[index]
                index += 1
        # The worlds a key opens, with the keys that open each of them
        self.keys_of: dict[int, list[str]] = {}
        for key, opened in self.locks.items():
            for _, player in opened:
                self.keys_of.setdefault(player, []).append(key)

    def create_regions(self) -> None:
        menu = Region(self.origin_region_name, self.player, self.multiworld)
        self.multiworld.regions.append(menu)
        for key, location_name in getattr(self, "key_locations", {}).items():
            region = Region(f"Behind {key}", self.player, self.multiworld)
            self.multiworld.regions.append(region)
            # Reached by that key, so the key's item is the only way to its location
            menu.connect(region, key, lambda state, item=key, owner=self.player: state.has(item, owner))
            location = LockageddonLocation(self.player, location_name, self.location_name_to_id[location_name],
                                           region)
            region.locations.append(location)

    def create_items(self) -> None:
        # As many items as locations: the pool stays even, no other world gives up a filler
        self.multiworld.itempool += [self.create_item(key) for key in getattr(self, "locks", {})]
        if self.options.early_keys:
            for key in getattr(self, "locks", {}):
                self.multiworld.early_items[self.player][key] = 1

    def create_item(self, name: str) -> Item:
        classification = ItemClassification.filler if name == FILLER else ItemClassification.progression
        return LockageddonItem(name, classification, self.item_name_to_id[name], self.player)

    def get_filler_item_name(self) -> str:
        return FILLER

    def set_rules(self) -> None:
        self.multiworld.completion_condition[self.player] = lambda state: True

    @classmethod
    def stage_pre_fill(cls, multiworld: MultiWorld) -> None:
        """
        Lock the worlds: only now, after every world's own pre_fill. Some place their items inside their own world
        first (A Link Between Worlds its dungeon keys), checked with a state of their own items only, which never has
        a key: with the lock already on, nothing of their world would be reachable. Before the main fill, which
        starts with the early items (our keys among them), the lock is on. (Stage methods run sorted by class name: a
        world whose stage_pre_fill sorts after this one still sees the lock.)
        """
        for world in multiworld.get_game_worlds(GAME):
            for player, keys in world.keys_of.items():
                origin = multiworld.get_region(multiworld.worlds[player].origin_region_name, player)
                # Any one of the world's keys opens it
                rule = lambda state, items=tuple(keys), owner=world.player: state.has_any(items, owner)
                for location in origin.locations:
                    add_rule(location, rule)
                for exit_ in origin.exits:
                    add_rule(exit_, rule)

    # The key rules sit on the locked world's entrances, but the generator only recomputes which regions a player can
    # reach when that player's own items change. A key belongs to this slot, so collecting it must also mark every
    # world it opens as changed, or their regions would stay unreachable even with the key.
    # (Depends on Archipelago's CollectionState: stale, reachable_regions and blocked_connections per player, as 0.6.8
    # has them. A world made without generate_early has no locks.)
    def collect(self, state: CollectionState, item: Item) -> bool:
        changed = super().collect(state, item)
        if changed:
            for _, player in getattr(self, "locks", {}).get(item.name, ()):
                state.stale[player] = True
        return changed

    # A key taken out of a state closes its worlds again for the state (it works out again which of their other keys are in): what the state reached of
    # them can't be trusted any more (as Archipelago does for the item's own player's regions when it removes an item)
    def remove(self, state: CollectionState, item: Item) -> bool:
        changed = super().remove(state, item)
        if changed:
            for _, player in getattr(self, "locks", {}).get(item.name, ()):
                state.reachable_regions[player] = set()
                state.blocked_connections[player] = set()
                state.stale[player] = True
        return changed

    def fill_slot_data(self) -> Mapping[str, Any]:
        """key -> the slots it opens (any one key of a slot opens it) and the location it hands out."""
        return {"locks": {key: {"slots": [name for name, _ in opened],
                                "location": self.key_locations[key],
                                "location_id": self.location_name_to_id[self.key_locations[key]]}
                          for key, opened in getattr(self, "locks", {}).items()}}


class LockageddonLocation(Location):
    game = GAME

    def __init__(self, player: int, name: str, address: int, parent: Region):
        super().__init__(player, name, address, parent)
