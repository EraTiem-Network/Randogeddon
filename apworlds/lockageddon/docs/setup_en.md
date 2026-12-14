# Lockageddon

Add one slot of this game to the session and list the worlds that start locked:

```yaml
name: Lockageddon
game: Lockageddon
Lockageddon:
  locked_worlds: ["Alice-Celeste"]          # each has keys of its own
  sync_locks: [["Bob-Yacht", "Carol-Ship"]] # one key opens both
  keys_min: 1                               # keys a world gets: picked by chance, per world,
  keys_max: 3                               # between these two; any one of them opens it
  keys_per_slot: {"Alice-Celeste": "2"}     # a number or a range like "1-3" for one world
  early_keys: false                         # true: keys are reachable from the start
  progression_balancing: 50
  accessibility: full
```

Every key is placed somewhere else in the multiworld, and has a location in this slot that hands out one more item
when the key is found. At most 128 keys in all, 16 for a world.
