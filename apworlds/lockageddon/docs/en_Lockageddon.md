# Lockageddon

Some worlds of the multiworld start locked and open once a key is found in another world.

Nobody plays this game. Each key is an item ("Lockageddon Key 1", "Lockageddon Key 2", ...) with one location of its
own ("Key Location 1", ...) that only that key opens, so the item pool stays even and no other world gives up a filler.
The location holds an ordinary item of the multiworld; when its key is found, the game server checks the location
itself and the item goes out.

A world can have several keys, and any one of them opens it. A SyncLock is a group of worlds that one key opens
together. Nothing in a locked world is reachable for the generator until one of its keys is found, so the seed stays
completable. A multiworld has at most one Lockageddon slot, and at least one world must stay open.

See the setup guide for the options.
