defmodule Randogeddon.Gateway.Apworlds.Library do
  @moduledoc """
  The APWorld library's files and its Python, done by the caller of `Randogeddon.Gateway.Apworlds`, which holds the
  library meanwhile: the uploads of each release under `library/<release>/`, the files put by hand into the server's
  `custom_worlds/` (`manual`, for every release), each release's own `custom_worlds/` made of exactly these, and its
  games listed by `list_games.py`, their guides read by `game_guides.py` (both next to serve.py), as Archipelago's user.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.ReleaseInfo
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SharedFolder

  # Archipelago's generic world: in every release, not a game anyone plays
  @generic_world "Archipelago"
  # How many of a script's last lines are kept (for its error)
  @kept_lines 20

  @typedoc """
  The library's settings: `ap_root` (the releases), `library` (the uploads, `<data>/apworlds`), `versions`
  (`Randogeddon.Gateway.Apworlds.Versions`), `manual` (the
  server's `custom_worlds/`, `nil`: none), `python`, `user` (Archipelago's; `nil`: the gateway's own), `temp_parent`
  (`ProcessTemp`'s), `list_time` (ms a listing may take), `kept` (the uploads are in the database too:
  `Randogeddon.Gateway.KeptLibrary`).
  """
  @type config :: %{
          ap_root: Path.t(),
          library: Path.t(),
          versions: Path.t(),
          manual: Path.t() | nil,
          python: String.t(),
          user: ProcessUser.t() | nil,
          temp_parent: Path.t() | nil,
          list_time: pos_integer(),
          kept: boolean()
        }

  @doc "Only releases the gateway has: their names become paths."
  @spec require_release(config(), String.t()) :: :ok | {:error, String.t()}
  def require_release(config, version) do
    if installed?(config, version) do
      :ok
    else
      {:error, "Archipelago #{ConnectionLimits.printable(version)} is not installed in this gateway"}
    end
  end

  @doc "Whether `version` is one of the gateway's releases."
  @spec installed?(config(), String.t()) :: boolean()
  def installed?(config, version), do: version in Archipelago.versions(config.ap_root)

  @doc "The library of `version`, sorted by name: none for a name that isn't an installed release (it would be a path)."
  @spec uploads(config(), String.t()) :: [Path.t()]
  def uploads(config, version) do
    if installed?(config, version), do: apworlds_in(Path.join(config.library, version)), else: []
  end

  @doc "The files put on the server by hand (`custom_worlds/`), sorted by name."
  @spec manual_files(config()) :: [Path.t()]
  def manual_files(%{manual: nil}), do: []
  def manual_files(config), do: apworlds_in(config.manual)

  defp apworlds_in(dir) do
    case File.ls(dir) do
      {:ok, names} ->
        names |> Enum.filter(&String.ends_with?(&1, ".apworld")) |> Enum.sort() |> Enum.map(&Path.join(dir, &1))

      {:error, _reason} ->
        []
    end
  end

  @doc "The library's file `name` for `version` (uploaded, else put by hand); `nil`: none."
  @spec file_of(config(), String.t(), String.t()) :: Path.t() | nil
  def file_of(config, version, name) do
    Enum.find(uploads(config, version), &(Path.basename(&1) == name)) ||
      Enum.find(manual_files(config), &(Path.basename(&1) == name))
  end

  @doc "The release a library file was copied from (its `.from` marker); `nil`: uploaded for its own."
  @spec origin(Path.t()) :: String.t() | nil
  def origin(file) do
    case File.read(file <> ".from") do
      {:ok, text} -> String.trim(text)
      {:error, _reason} -> nil
    end
  end

  @doc """
  The release's `custom_worlds/`: the hand-placed APWorlds, then its library (which wins on equal names). Only a file
  that changed is copied (one of the same size and modification time is left), first beside its place and then moved
  there at once: a process that imports from it meanwhile has the old file or the new one, never half of one. Raises
  where it can't be done.
  """
  @spec sync!(config(), String.t()) :: :ok
  def sync!(config, version) do
    :ok = ok!(require_release(config, version))
    target = worlds(config, version)
    unless File.dir?(target), do: make!(target)
    own!(config, target)
    wanted = Map.new(manual_files(config) ++ uploads(config, version), &{Path.basename(&1), &1})

    target
    |> File.ls!()
    |> Enum.filter(&stale?(&1, wanted))
    |> Enum.each(&File.rm(Path.join(target, &1)))

    Enum.each(wanted, fn {name, source} -> place!(config, target, name, source) end)
  end

  @doc "Where the release's `custom_worlds/` is: in the image a link, to a volume."
  @spec worlds(config(), String.t()) :: Path.t()
  def worlds(config, version) do
    folder = Path.expand(Path.join([config.ap_root, version, "custom_worlds"]))

    case File.read_link(folder) do
      {:ok, to} -> Path.expand(to, Path.dirname(folder))
      {:error, _none} -> folder
    end
  end

  # A release the volume doesn't know yet: as the image makes it, its group's (its parent's) only to read
  defp make!(target) do
    File.mkdir_p!(target)
    File.chmod!(target, 0o2750)
  end

  # An APWorld no longer wanted there, or a copy left half-made
  defp stale?(name, wanted) do
    (String.ends_with?(name, ".apworld") and not Map.has_key?(wanted, name)) or String.ends_with?(name, ".apworld.new")
  end

  # The gateway's own folder in a directory Archipelago's user can't change: a link there, or another's folder, would
  # lead what is deleted and written here elsewhere
  defp own!(config, target) do
    File.mkdir_p!(config.library)

    own =
      case {File.lstat(target), File.lstat(config.library)} do
        {{:ok, %File.Stat{type: :directory, uid: uid}}, {:ok, %File.Stat{uid: uid}}} -> true
        {{:ok, %File.Stat{type: :directory}}, {:error, _reason}} -> true
        _ -> false
      end

    own or raise "#{target} is no folder of the gateway's own: its APWorlds aren't put there"
  end

  defp place!(config, target, name, source) do
    placed = Path.join(target, name)
    %File.Stat{size: size, mtime: mtime} = File.stat!(source, time: :posix)

    case File.stat(placed, time: :posix) do
      {:ok, %File.Stat{size: ^size, mtime: ^mtime}} ->
        :ok

      _ ->
        copy = placed <> ".new"
        File.cp!(source, copy)
        File.touch!(copy, mtime)
        # Archipelago's user reads it, and only reads it (its group, whatever the library's file had)
        _ = config.user && ProcessUser.readable(config.user, copy)
        File.rename!(copy, placed)
    end
  end

  @doc "Loads the release's worlds with list_games.py (next to serve.py) and sorts out where each game comes from."
  @spec list(config(), String.t()) :: ReleaseInfo.t()
  def list(config, version) do
    sync!(config, version)

    case run_script(config, version, {"list_games.py", "games.json"}, []) do
      {:ok, text} -> listing(config, version, text)
      {:error, last} -> %ReleaseInfo{version: version, error: "Listing the games failed: #{last}"}
    end
  end

  defp listing(config, version, text) do
    case parse_listing(text) do
      {:ok, games, failed} ->
        uploaded = config |> uploads(version) |> MapSet.new(&Path.basename/1)

        games =
          games
          |> Enum.reject(&(&1.game == @generic_world))
          |> Enum.map(&Map.put(&1, :source, source(&1.apworld, uploaded)))
          |> Enum.sort_by(&String.downcase(&1.game))

        %ReleaseInfo{version: version, games: games, failed: failed}

      {:error, why} ->
        %ReleaseInfo{version: version, error: "Listing the games failed: its answer doesn't read (#{why})"}
    end
  end

  defp source(nil, _uploaded), do: :bundled
  defp source(apworld, uploaded), do: if(MapSet.member?(uploaded, apworld), do: :uploaded, else: :manual)

  defp parse_listing(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, games} <- ApiJson.list(object, "games", [], &listed_game/1),
         {:ok, failed} <- ApiJson.list(object, "failed", [], &failed/1) do
      {:ok, games, failed}
    end
  end

  defp listed_game(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, apworld} <- ApiJson.optional_string(object, "apworld"),
         {:ok, module} <- ApiJson.optional_string(object, "module"),
         {:ok, needs_file} <- ApiJson.optional_string(object, "needsFile") do
      {:ok, %{game: game, apworld: apworld, module: module, needs_file: needs_file}}
    end
  end

  defp failed(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, reason} <- ApiJson.string(object, "reason", :required) do
      {:ok, %{name: name, reason: reason}}
    end
  end

  @doc """
  `game`'s locations in release `version` (Archipelago's name of each, to its ID), from list_games.py `--locations`,
  with the release's `custom_worlds/` as it is; why there are none (no such game, Python failed).
  """
  @spec read_locations(config(), String.t(), String.t()) ::
          {:ok, %{optional(String.t()) => integer()}} | {:error, String.t()}
  def read_locations(config, version, game) do
    case run_script(config, version, {"list_games.py", "locations.json"}, ["--locations", game]) do
      {:ok, text} -> location_answer(text)
      {:error, last} -> {:error, "list_games.py failed: #{last}"}
    end
  end

  defp location_answer(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, locations} <- ApiJson.map(object, "locations", %{}, &location_id/1),
         {:ok, nil} <- ApiJson.optional_string(object, "error") do
      {:ok, locations}
    else
      {:ok, error} -> {:error, error}
      {:error, why} -> {:error, "list_games.py's answer doesn't read: #{why}"}
    end
  end

  defp location_id(value) when is_integer(value), do: {:ok, value}
  defp location_id(_value), do: {:error, "not a number"}

  @doc """
  What game_guides.py (next to serve.py) knows of release `version`'s games, with its `custom_worlds/` as it is: each
  game's JSON object by its name; why there is nothing (Python failed). A line that doesn't read is left out.
  """
  @spec read_guides(config(), String.t()) :: {:ok, %{optional(String.t()) => String.t()}} | {:error, String.t()}
  def read_guides(config, version) do
    case run_script(config, version, {"game_guides.py", "guides.jsonl"}, []) do
      {:ok, text} -> {:ok, text |> String.split("\n", trim: true) |> Enum.flat_map(&guide_line/1) |> Map.new()}
      {:error, last} -> {:error, "game_guides.py failed: #{last}"}
    end
  end

  # A copy of its own: a part of the whole text would keep all of it
  defp guide_line(line) do
    case ApiJson.decode_object(line) do
      {:ok, %{"game" => game}} when is_binary(game) and game != @generic_world -> [{game, :binary.copy(line)}]
      _none -> []
    end
  end

  # A script next to serve.py run to its end in a temporary directory, its answer file read; else its last lines, in one
  defp run_script(config, version, {script, answer}, arguments) do
    home = Path.join(config.ap_root, version)
    {:ok, work} = ProcessTemp.make(Path.rootname(answer), parent: config.temp_parent, user: config.user)

    try do
      command = [Archipelago.python(home, config.python), script, Path.expand(Path.join(work, answer))] ++ arguments
      confine = Confine.with_logs(Confine.script(work), home)
      options = [start: [user: config.user, confine: confine], limit: config.list_time]

      case ProcessRun.run(command, home, {:queue.new(), 0}, &keep/2, options) do
        {:ok, %{status: 0, acc: {lines, _count}}} -> written(work, answer, lines)
        {:ok, %{acc: {lines, _count}}} -> {:error, last_lines(lines)}
        {:error, reason} -> {:error, "it could not be started: #{inspect(reason)}"}
      end
    after
      ProcessTemp.remove(work)
    end
  end

  # Written by Archipelago's user: only a regular file is read, never through a link
  defp written(work, answer, lines) do
    with %{type: :regular, size: size} when size > 0 <- SharedFolder.file(work, answer),
         {:ok, text} <- SharedFolder.read_text(work, answer, SeedFiles.max_answer_file()) do
      {:ok, text}
    else
      _ -> {:error, last_lines(lines)}
    end
  end

  # Only its end is of use (the error): its last lines
  defp keep(line, {lines, count}) when count >= @kept_lines, do: {:queue.in(line, :queue.drop(lines)), count}
  defp keep(line, {lines, count}), do: {:queue.in(line, lines), count + 1}

  defp last_lines(lines) do
    lines
    |> :queue.to_list()
    |> Enum.join("\n")
    |> String.trim()
    |> String.split("\n")
    |> Enum.take(-3)
    |> Enum.join(" ")
  end

  defp ok!(:ok), do: :ok
  defp ok!({:error, why}), do: raise(why)
end
