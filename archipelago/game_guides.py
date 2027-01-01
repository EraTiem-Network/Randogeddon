"""Write what this Archipelago release knows of its games for the games' pages: one JSON object a line, a game each.

Usage: python game_guides.py <out.jsonl>
Loads the worlds as Generate.py does (bundled ones and the apworlds in custom_worlds/). Of each: what it is, its
version, its options in their groups, the YAML template Archipelago makes of them, its presets, and the guides in its
docs/. What a world has wrong is left out, never the whole game.
"""
import json
import logging
import os
import pkgutil
import sys
import tempfile
from inspect import cleandoc

import Options
from Utils import get_file_safe_name
from worlds.AutoWorld import AutoWorldRegister

# Archipelago writes its settings (host.yaml) again as it ends: not from here
if "settings" in sys.modules:
    sys.modules["settings"].skip_autosave = True

# A list of values longer than this (every item's name, say) says only how many there are
MOST_VALUES = 60
# A guide longer than this is cut
MOST_TEXT = 400_000


def attempt(what: str, read, default):
    """[read]'s answer; an APWorld's own code may fail in any way: [default] then, and why to the log."""
    try:
        return read()
    except Exception as e:
        logging.warning("%s: %s: %s", what, type(e).__name__, e)
        return default


def text(value) -> str:
    return cleandoc(value).strip() if isinstance(value, str) else ""


def plain(value):
    """An option's default as JSON has it: as is where it is plain, sets sorted, anything else as its text."""
    if value is None or isinstance(value, (bool, int, float, str)):
        return value
    if isinstance(value, (set, frozenset)):
        return sorted(map(str, value))
    if isinstance(value, (list, tuple)):
        return [plain(one) for one in value]
    if isinstance(value, dict):
        return {str(key): plain(one) for key, one in value.items()}
    return str(value)


def kind(option) -> str:
    # Depends on (Archipelago 0.6.8): Options' classes; the special ones before those they are made of
    for name, base in (
        ("toggle", Options.Toggle),
        ("text_choice", Options.TextChoice),
        ("choice", Options.Choice),
        ("range", Options.Range),
        ("text", Options.FreeText),
        ("dict", Options.OptionDict),
        ("set", Options.OptionSet),
        ("list", Options.OptionList),
    ):
        if issubclass(option, base):
            return name
    return "other"


def option_entry(name: str, option) -> dict:
    entry = {
        "name": name,
        "label": str(getattr(option, "display_name", name)),
        "kind": kind(option),
        "text": text(option.__doc__),
    }
    default = option.default
    if entry["kind"] in ("toggle", "choice", "text_choice"):
        names = option.name_lookup
        entry["values"] = [str(one) for value, one in names.items() if value != "random"]
        if entry["kind"] == "toggle":
            entry["values"] = ["false", "true"]
            default = "true" if default else "false"
        else:
            default = names.get(default, default)
    elif entry["kind"] == "range":
        entry["from"], entry["to"] = int(option.range_start), int(option.range_end)
        entry["named"] = {str(key): int(value) for key, value in getattr(option, "special_range_names", {}).items()}
    elif entry["kind"] in ("set", "list", "dict"):
        keys = sorted(map(str, getattr(option, "valid_keys", None) or []))
        entry["count"] = len(keys)
        entry["values"] = keys if len(keys) <= MOST_VALUES else []
    entry["default"] = plain(default)
    return entry


def groups(game: str, world) -> list:
    # Depends on (Archipelago 0.6.8): Options.get_option_groups (a group's name -> an option's name -> its class), the
    # options a template has; an OptionGroup's start_collapsed
    collapsed = {group.name for group in world.web.option_groups if getattr(group, "start_collapsed", False)}
    found = []
    for name, options in Options.get_option_groups(world).items():
        entries = [
            attempt(f"{game}: {key}", lambda key=key, option=option: option_entry(key, option), None)
            for key, option in options.items()
        ]
        entries = [entry for entry in entries if entry]
        if entries:
            found.append({"name": str(name), "collapsed": name in collapsed, "options": entries})
    return found


def preset_value(option, given):
    """A preset's value as the default of an option entry is: a choice by its name, a toggle "true" or "false"."""
    what = kind(option)
    if what not in ("toggle", "choice", "text_choice") or given == "random":
        return plain(given)
    # Depends on (Archipelago 0.6.8): an option's from_any (a name, a number, a switch), name_lookup
    value = option.from_any(given).value
    if what == "toggle":
        return "true" if value else "false"
    return plain(option.name_lookup.get(value, value))


def presets(game: str, world, folder: str) -> list:
    options = attempt(f"{game}: options", lambda: {
        key: option for group in Options.get_option_groups(world).values() for key, option in group.items()
    }, {})
    found = []
    for name, given in attempt(f"{game}: presets", lambda: dict(world.web.options_presets), {}).items():
        values = {}
        for key, value in attempt(f"{game}: {name}", lambda given=given: dict(given), {}).items():
            if key in options:
                read = attempt(f"{game}: {name}: {key}",
                               lambda key=key, value=value: preset_value(options[key], value), None)
                if read is not None:
                    values[str(key)] = read
        found.append({"name": str(name), "template": read_template(folder, game, str(name)), "values": values})
    return found


def doc(world, file: str) -> str:
    """A file of the world's docs/, from its folder or its .apworld."""
    if not file or "/" in file or "\\" in file or ".." in file:
        return ""
    data = pkgutil.get_data(world.__module__, f"docs/{file}")
    return (data or b"").decode("utf-8-sig", "replace")[:MOST_TEXT]


def guides(game: str, world) -> list:
    # Depends on (Archipelago 0.6.8): a WebWorld's tutorials (Tutorial) and game_info_languages, whose files are
    # docs/<language>_<game>.md (the game's own name, or it as a file's name)
    found = []
    for language in attempt(f"{game}: info", lambda: list(world.web.game_info_languages), []):
        for file in dict.fromkeys((f"{language}_{game}.md", f"{language}_{get_file_safe_name(game)}.md")):
            content = attempt(f"{game}: {file}", lambda file=file: doc(world, file), "")
            if content:
                found.append({"kind": "info", "title": "", "description": "", "language": str(language),
                              "authors": [], "text": content})
                break
    for tutorial in attempt(f"{game}: tutorials", lambda: list(getattr(world.web, "tutorials", [])), []):
        content = attempt(f"{game}: guide", lambda tutorial=tutorial: doc(world, tutorial.file_name), "")
        if content:
            found.append({
                "kind": "guide",
                "title": str(tutorial.tutorial_name),
                "description": text(tutorial.description),
                "language": str(tutorial.language),
                "authors": [str(one) for one in tutorial.authors],
                "text": content,
            })
    return found


def templates(folder: str) -> dict:
    """Each game's YAML template as Archipelago makes it, by the file's name; a world that breaks it ends it there."""
    # Depends on (Archipelago 0.6.8): Options.generate_yaml_templates(folder, generate_hidden), which writes
    # <game as a file's name>.yaml, its presets under Presets/, and raises at the first world that fails
    worlds = dict(AutoWorldRegister.world_types)
    for game, world in worlds.items():
        AutoWorldRegister.world_types.clear()
        AutoWorldRegister.world_types[game] = world
        target = os.path.join(folder, get_file_safe_name(game))
        attempt(f"{game}: template", lambda: Options.generate_yaml_templates(target), None)
    AutoWorldRegister.world_types.update(worlds)
    return worlds


def read_template(folder: str, game: str, preset: str = "") -> str:
    name = get_file_safe_name(game + (f" - {preset}" if preset else "")) + ".yaml"
    path = os.path.join(folder, get_file_safe_name(game), *(["Presets"] if preset else []), name)
    if not os.path.isfile(path):
        return ""
    with open(path, encoding="utf-8-sig") as f:
        return f.read()


def guide(game: str, world, folder: str) -> dict:
    web = world.web
    options_page = getattr(web, "options_page", True)
    return {
        "game": game,
        "hidden": bool(getattr(world, "hidden", False)),
        "about": text(world.__doc__),
        "version": attempt(f"{game}: version", lambda: world.world_version.as_simple_string(), ""),
        "bugs": str(getattr(web, "bug_report_page", None) or ""),
        "optionsPage": options_page if isinstance(options_page, str) else "",
        "groups": attempt(f"{game}: options", lambda: groups(game, world), []),
        "template": read_template(folder, game),
        "presets": presets(game, world, folder),
        "guides": guides(game, world),
    }


def main() -> None:
    with tempfile.TemporaryDirectory() as folder, open(sys.argv[1], "w", encoding="utf-8") as out:
        templates(folder)
        for game, world in AutoWorldRegister.world_types.items():
            found = attempt(game, lambda: guide(game, world, folder), None)
            if found:
                # ASCII only: no line break of any kind inside a line
                out.write(json.dumps(found) + "\n")


if __name__ == "__main__":
    main()
