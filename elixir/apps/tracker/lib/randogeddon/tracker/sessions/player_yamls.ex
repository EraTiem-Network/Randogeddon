defmodule Randogeddon.Tracker.Sessions.PlayerYamls do
  @moduledoc """
  What the admin panel needs to know of the uploaded player YAMLs before generating: each slot's name and game.
  Generate.py checks everything else. A file can hold several slots (YAML documents separated by `---`); a weighted game
  (`game: {A: 1, B: 1}`) is shown as "A / B". A file that isn't a player YAML, or has a document that isn't one, is
  `invalid`: the panel refuses it.

  The problems are refusals here; the answer words them in English, with their codes (the web app words them itself). A
  document is read by `Randogeddon.Tracker.Sessions.YamlText`.
  """

  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Sessions.GameVersions
  alias Randogeddon.Tracker.Sessions.YamlText
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.PlayerText

  # The most files and slots one session takes (a generation is the gateway's heaviest work)
  @max_files 100
  @max_slots 250

  # The longest slot name Archipelago keeps as it is: Generate.py's `handle_name` cuts a name to 16 characters (code
  # points, after stripping). A longer one would be another name in the seed than the panel's and the locks'
  @max_name 16

  # What Archipelago's `handle_name` changes in a name: it replaces exactly `%number%`, `%player%` and `%%`, then runs
  # it through Python's `str.format`, which fails the generation on a lone brace. So every brace is refused, and `%`
  # only in those three; a lone `%` stays as written
  @placeholders ~r/[{}]|%%|%player%|%number%/
  @separator ~r/^---\s*$/m
  @yaml_file ~r/\A.+\.ya?ml\z/iu

  # The lock slot's names in a seed made in the admin panel: World Locks' before, Lockageddon's now
  @locks_slots ["locks", "lockageddon"]

  @typedoc "A slot found in an uploaded YAML."
  @type world :: %{file_name: String.t(), name: String.t(), game: String.t()}

  @typedoc """
  The slots of the YAMLs, what's wrong with them, the files that aren't player YAMLs, and the versions their
  games can be picked from (`Randogeddon.Tracker.Sessions.NewSession` adds them): `InspectResult`.
  """
  @type result :: %{
          worlds: [world()],
          problems: [Refusal.t()],
          invalid: [String.t()],
          versions: [GameVersions.t()]
        }

  @doc "The most files one session takes."
  @spec max_files() :: pos_integer()
  def max_files, do: @max_files

  @doc "The most slots one session takes."
  @spec max_slots() :: pos_integer()
  def max_slots, do: @max_slots

  @doc """
  Whether `name` is the lock slot's to Archipelago: Generate.py takes each name once, compared in lower case (as the
  duplicates in `inspect_files/2` are told).
  """
  @spec locks_slot?(String.t()) :: boolean()
  def locks_slot?(name), do: String.downcase(name) in @locks_slots

  @doc """
  `files`' slots and their problems. `locks`: the session uses locks, so a slot named like the lock slot is a problem
  too (not an invalid file: it is a player YAML, and the locks may still be switched off).
  """
  @spec inspect_files([GenerateRequest.yaml()], boolean()) :: result()
  def inspect_files(files, locks \\ false)

  # Too many aren't even read
  def inspect_files(files, _locks) when length(files) > @max_files,
    do: %{worlds: [], problems: [Refusal.of(:too_many_yamls, max: @max_files)], invalid: [], versions: []}

  def inspect_files(files, locks) do
    found = Enum.flat_map(files, &slots_of/1)
    worlds = for {:world, world} <- found, do: world
    refused = for {:refused, refusal} <- found, do: refusal
    invalid = refused |> Enum.map(& &1.args["file"]) |> Enum.uniq()
    # A refused file's slots don't count
    valid = Enum.reject(worlds, &(&1.file_name in invalid))
    named = if locks, do: Enum.filter(valid, &locks_slot?(&1.name)), else: []

    problems =
      refused ++
        if(length(worlds) > @max_slots, do: [Refusal.of(:too_many_slots, max: @max_slots)], else: []) ++
        duplicates(worlds) ++
        Enum.map(named, &Refusal.of(:yaml_locks_slot, file: &1.file_name, name: &1.name))

    %{worlds: valid, problems: problems, invalid: invalid, versions: []}
  end

  # The slots called the same (whatever their case), in the order of the first of each
  defp duplicates(worlds) do
    by_name = Enum.group_by(worlds, &String.downcase(&1.name))
    names = worlds |> Enum.map(&String.downcase(&1.name)) |> Enum.uniq()

    for name <- names, [first, _second | _others] = same <- [Map.fetch!(by_name, name)] do
      files = Enum.map_join(same, ", ", & &1.file_name)
      Refusal.of(:yaml_duplicate, n: length(same), name: first.name, files: files)
    end
  end

  # One file's slots and problems, a document after the other
  defp slots_of(%{file_name: file, content: content}) do
    if Regex.match?(@yaml_file, file) do
      case @separator |> Regex.split(content) |> Enum.reject(&(String.trim(&1) == "")) do
        [] -> [refused(file, :yaml_empty)]
        documents -> Enum.map(documents, &slot_of(file, &1))
      end
    else
      [refused(file, :yaml_file)]
    end
  end

  defp refused(file, problem, args \\ []), do: {:refused, Refusal.of(problem, [file: file] ++ args)}

  defp slot_of(file, document) do
    case YamlText.read(document) do
      {:ok, {:map, entries}} -> slot(file, entries, name_of(entries), game_of(entries))
      _other -> refused(file, :yaml_not_player)
    end
  end

  defp name_of(entries) do
    case value(entries, "name") do
      {:scalar, name} -> String.trim(name)
      _other -> ""
    end
  end

  defp game_of(entries) do
    case value(entries, "game") do
      {:scalar, game} -> game
      {:map, games} -> Enum.map_join(games, " / ", fn {game, _weight} -> game end)
      _other -> ""
    end
  end

  defp value(entries, key), do: Enum.find_value(entries, fn {name, node} -> if name == key, do: node end)

  defp slot(file, _entries, "", _game), do: refused(file, :yaml_no_name)

  defp slot(file, entries, name, game) do
    case name_problem(name) do
      nil -> slot_of_game(file, entries, name, game)
      {problem, args} -> refused(file, problem, args)
    end
  end

  defp name_problem(name) do
    cond do
      # A slot's name is a part of the panel's paths (`.` and `..` would move them), and the feed shows it as one line
      name in [".", ".."] or PlayerText.unsafe_text?(name) -> {:yaml_name_characters, []}
      # A name Archipelago would change is another name in the seed than the one the panel and the locks know
      length(String.codepoints(name)) > @max_name -> {:yaml_name_too_long, [name: name, max: @max_name]}
      Regex.match?(@placeholders, name) -> {:yaml_name_placeholder, [name: name]}
      true -> nil
    end
  end

  defp slot_of_game(file, entries, name, game) do
    cond do
      # The locks slot comes from "starts locked" in the panel, in whatever form a YAML could roll it
      could_be_locks?(entries) -> refused(file, :yaml_world_locks, name: name)
      game == "" -> refused(file, :yaml_no_game, name: name)
      true -> {:world, %{file_name: file, name: name, game: game}}
    end
  end

  # Whether a document could be a World Locks or Lockageddon slot in any way Archipelago rolls a YAML's `game`
  # (Generate.py's `get_choice`): the plain name, a key of a weighted map whatever its weight (0 too: refused all the
  # same), an element of a list. Or set it afterwards: a root `triggers` or `linked_options` entry can set any root
  # option, `game` too (they are rolled before `game` is), so one that names the game anywhere is refused as well
  defp could_be_locks?(entries) do
    Enum.any?(["game", "triggers", "linked_options"], &names_locks?(value(entries, &1)))
  end

  # Whether a node names a lock game anywhere: a text, a map's key, a list's element, at any depth (case aside)
  defp names_locks?({:scalar, text}), do: locks_game?(text)

  defp names_locks?({:map, entries}),
    do: Enum.any?(entries, fn {key, node} -> locks_game?(key) or names_locks?(node) end)

  defp names_locks?({:list, items}), do: Enum.any?(items, &names_locks?/1)
  defp names_locks?({:tagged, node}), do: names_locks?(node)
  defp names_locks?(_nothing), do: false

  defp locks_game?(text) do
    wanted = text |> String.trim() |> String.downcase()
    Enum.any?(Model.lock_games(), &(String.downcase(&1) == wanted))
  end

  @doc "The games of `worlds` that aren't in `games` (a release's), each game of a weighted one on its own."
  @spec missing_games([world()], [String.t()]) :: [String.t()]
  def missing_games(worlds, games), do: Enum.reject(games_of(worlds), &(&1 in games))

  @doc "The games of `worlds`, each game of a weighted one on its own, each once."
  @spec games_of([world()]) :: [String.t()]
  def games_of(worlds), do: worlds |> Enum.flat_map(&String.split(&1.game, " / ")) |> Enum.uniq()
end
