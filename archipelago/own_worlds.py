"""The APWorlds beside Archipelago's own worlds: the release's custom_worlds/, or a folder of the run's own in its place
(a session that stays on other versions than the library's newest), named by the variable RANDOGEDDON_WORLDS.

  use()       a process of its own, before its first import of the worlds: all of them (Generate.py)
  bundled()   a zygote, before that import: none of them, only the worlds Archipelago brings
  add(games)  a zygote's fork, shut in to its session: those of its session's games

So an APWorld's code never runs where another session is forked from, and only in the sessions that play it.
"""
import logging
import os
import sys
import zipfile

VARIABLE = "RANDOGEDDON_WORLDS"
# What no folder can be made of: the worlds go without custom ones
NOWHERE = "/dev/null/none"


def own_folder():
    """The folder the variable names; None: it is unset."""
    folder = os.environ.get(VARIABLE)
    if not folder:
        return None
    if not os.path.isdir(folder):
        raise SystemExit(f"{VARIABLE}: no folder {folder}")
    return folder


def take(folder: str):
    """The worlds' import takes [folder] for custom_worlds/; gives back what undoes it."""
    # Depends on (Archipelago 0.6.8): worlds/__init__.py taking its user_folder from Utils.user_path("custom_worlds"),
    # and going without one where os.makedirs() can't make it
    import Utils
    user_path = Utils.user_path
    Utils.user_path = lambda *path: folder if path == ("custom_worlds",) else user_path(*path)

    def undo() -> None:
        Utils.user_path = user_path

    return undo


def use() -> None:
    folder = own_folder()
    if folder is None:
        return
    if "worlds" in sys.modules:
        raise SystemExit(f"{VARIABLE}: the worlds are imported already")
    take(folder)


def bundled() -> None:
    """Archipelago's own worlds imported, without any APWorld beside them."""
    undo = take(NOWHERE)
    try:
        import worlds  # noqa: F401
    finally:
        undo()


def add(games) -> None:
    """The APWorlds of [games] imported beside the worlds there are; nothing where every game has its world."""
    import worlds
    from worlds.AutoWorld import AutoWorldRegister
    registered = AutoWorldRegister.world_types
    missing = sorted(game for game in games if game not in registered)
    if not missing:
        return
    import Utils
    folder = own_folder() or Utils.user_path("custom_worlds")
    left = found(worlds, folder, set(registered))
    for game in missing:
        likely = [(rank, one) for one in left if (rank := likelihood(one[1], game)) is not None]
        for _rank, (source, container) in sorted(likely, key=lambda one: one[0]):
            if game in registered:
                break
            left.remove((source, container))
            load(worlds, registered, source, container)
        if game not in registered:
            logging.warning(f"No APWorld has the game {game}")


# Depends on (Archipelago 0.6.8): worlds/__init__.py's WorldSource(path, is_zip, relative), its load(), its
# add_apworld_spec() (an APWorld found by the imports of others, without running it), version_tuple and
# network_data_package; APWorldContainer's read(), game, world_version, minimum_ap_version and maximum_ap_version;
# the order of two APWorlds of one game: the higher version first
def found(worlds, folder: str, registered: set) -> list:
    """The folder's APWorlds this release takes, each with its container: known to the imports, none of them run."""
    from worlds.Files import APWorldContainer, InvalidDataError
    taken = []
    for name in sorted(os.listdir(folder)) if os.path.isdir(folder) else ():
        if not name.endswith(".apworld") or name.startswith(("_", ".")):
            continue
        source = worlds.WorldSource(os.path.join(folder, name), is_zip=True, relative=False)
        container = APWorldContainer(source.path)
        try:
            container.read()
        except InvalidDataError:
            pass  # without a manifest: its game isn't known
        except (OSError, zipfile.BadZipFile) as error:
            logging.warning(f"{name} can't be read: {error}")
            continue
        lowest, highest = container.minimum_ap_version, container.maximum_ap_version
        if (lowest and lowest > worlds.version_tuple) or (highest and highest < worlds.version_tuple):
            logging.warning(f"{name} isn't for this Archipelago")
            continue
        if container.game not in registered:
            taken.append((source, container))
    taken.sort(key=lambda one: one[1].world_version or worlds.Version(0, 0, 0), reverse=True)
    for source, container in reversed(taken):
        worlds.add_apworld_spec(source, container)
    return taken


def likelihood(container, game: str):
    """How soon [container] is tried for [game] (the lowest first): its manifest names it; its file's name or its code
    does; it has no manifest (a game's name can be put together as its world is imported). None: another game's."""
    if container.game == game:
        return 0
    if os.path.basename(container.path).rsplit(".", 1)[0].casefold() == game.casefold():
        return 1
    with zipfile.ZipFile(container.path) as archive:
        sources = (archive.read(name) for name in archive.namelist() if name.endswith(".py"))
        if any(game.encode() in source for source in sources):
            return 1
    return 2 if container.game is None else None


def load(worlds, registered: dict, source, container) -> None:
    """One APWorld imported, with what Archipelago adds to its world from its manifest."""
    before = set(registered)
    source.load()
    for game in set(registered) - before:
        world = registered[game]
        if game == container.game:
            if container.world_version:
                world.world_version = container.world_version
            with zipfile.ZipFile(container.path) as archive:
                manifest = container.read_contents(archive)
            manifest.pop("version", None)
            manifest.pop("compatible_version", None)
            world.manifest = manifest
        worlds.network_data_package["games"][game] = world.get_data_package_data()
    # Depends on (Archipelago 0.6.8): settings.py finding the worlds' settings once, by this flag
    if "settings" in sys.modules:
        sys.modules["settings"]._world_settings_name_cache_updated = False
