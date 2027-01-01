"""The APWorlds of a session that stays on other versions than the library's newest: a folder of its own in place of
the release's custom_worlds/, named by the variable RANDOGEDDON_WORLDS (unset: the release's).

use() goes before the first import of Archipelago's worlds, which read their folder once.
"""
import os
import sys

VARIABLE = "RANDOGEDDON_WORLDS"


def use() -> None:
    folder = os.environ.get(VARIABLE)
    if not folder:
        return
    if not os.path.isdir(folder):
        raise SystemExit(f"{VARIABLE}: no folder {folder}")
    # A zygote's fork has the newest ones imported: it can't go back
    if "worlds" in sys.modules:
        raise SystemExit(f"{VARIABLE}: the worlds are imported already")
    # Depends on (Archipelago 0.6.8): worlds/__init__.py taking its user_folder from Utils.user_path("custom_worlds")
    import Utils
    user_path = Utils.user_path
    Utils.user_path = lambda *path: folder if path == ("custom_worlds",) else user_path(*path)
