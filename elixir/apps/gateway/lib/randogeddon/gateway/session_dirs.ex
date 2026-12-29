defmodule Randogeddon.Gateway.SessionDirs do
  @moduledoc """
  The sessions' files: `sessions/<id>/` holds a session's seed, its save and room.json for as long as the session
  exists, finished ones too. A deleted session's directory goes to `old/<id>-<time>/`, or is deleted for good. All but
  the save are working copies of what the database has (`Randogeddon.Gateway.KeptFiles`).

  `nil` or `:none`: nothing of the kind there; `{:error, reason}`: a file that can't be read. A name that isn't a
  session's ID raises `ArgumentError` (`dir/2` and what takes it).
  """

  require Logger

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Gateway.KeptFiles
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SeedZip
  alias Randogeddon.Gateway.SessionFile
  alias Randogeddon.Gateway.SharedFolder

  @enforce_keys [:data_dir]
  defstruct [:data_dir, kept: false]

  @type t :: %__MODULE__{data_dir: Path.t(), kept: boolean()}

  @typedoc "A file of the seed that belongs to a slot: its name in the seed, its slot, its bytes."
  @type slot_file :: %{name: String.t(), slot: pos_integer(), size: non_neg_integer()}

  @doc "The sessions' files in the data directory `data_dir`; `kept`: in the database too (`KeptFiles`)."
  @spec new(Path.t(), boolean()) :: t()
  def new(data_dir, kept \\ false), do: %__MODULE__{data_dir: data_dir, kept: kept}

  defp root(%__MODULE__{data_dir: data_dir}), do: Path.join(data_dir, "sessions")

  @doc "The session's directory; `ArgumentError` for what isn't a session's ID."
  @spec dir(t(), String.t()) :: Path.t()
  def dir(%__MODULE__{} = dirs, id) do
    if not SessionIds.valid?(id), do: raise(ArgumentError, "Not a session ID: #{inspect(id)}")
    Path.join(root(dirs), id)
  end

  @doc "The sessions that have a directory, sorted."
  @spec ids(t()) :: [String.t()]
  def ids(%__MODULE__{} = dirs) do
    dirs
    |> root()
    |> files()
    |> Enum.filter(&(File.dir?(&1) and SessionIds.valid?(Path.basename(&1))))
    |> Enum.map(&Path.basename/1)
    |> Enum.sort()
  end

  @doc "The session's seed file (the newest, should there be more), or `nil`."
  @spec seed(t(), String.t()) :: Path.t() | nil
  def seed(%__MODULE__{} = dirs, id) do
    if SessionIds.valid?(id), do: SeedFiles.newest_seed(dir(dirs, id))
  end

  @doc """
  The session's spoiler log, to hand out: the one completed after the seed (`spoiler_file/2`, a higher level than the
  seed's own: it replaces it) if it is a regular file there, else the seed zip's `*_Spoiler.txt`; `:none` if there is
  none.
  """
  @spec spoiler_log(t(), String.t()) :: {:ok, SessionFile.t()} | :none | {:error, SharedFolder.reason()}
  def spoiler_log(%__MODULE__{} = dirs, id) do
    completed = spoiler_file(dirs, id)

    if SharedFolder.file(Path.dirname(completed), Path.basename(completed)) do
      {:ok, SessionFile.new(completed)}
    else
      seed_spoiler(dirs, id)
    end
  end

  defp seed_spoiler(dirs, id) do
    with {:ok, zip, entries} <- seed_entries(dirs, id) do
      case Enum.find(entries, &String.ends_with?(&1.name, "_Spoiler.txt")) do
        nil -> :none
        entry -> {:ok, SessionFile.new(zip, entry.name)}
      end
    end
  end

  @doc "The spoiler log as text (`spoiler_log/2`); `:none` if there is none."
  @spec spoiler(t(), String.t()) :: {:ok, String.t()} | :none | {:error, SharedFolder.reason()}
  def spoiler(%__MODULE__{} = dirs, id) do
    with {:ok, file} <- spoiler_log(dirs, id), do: SessionFile.text(file)
  end

  @doc "The spoiler log completed after the seed (a higher level than the seed's own), if there is one."
  @spec spoiler_file(t(), String.t()) :: Path.t()
  def spoiler_file(%__MODULE__{} = dirs, id), do: Path.join(dir(dirs, id), "spoiler.txt")

  @doc "What the seed was generated from, to complete its spoiler log later: its YAMLs and `stages.json`."
  @spec generation_dir(t(), String.t()) :: Path.t()
  def generation_dir(%__MODULE__{} = dirs, id), do: Path.join(dir(dirs, id), "generation")

  @doc "The files of the session's seed that belong to a slot (patches, mods), as players may download them."
  @spec slot_files(t(), String.t()) :: {:ok, [slot_file()]} | {:error, SharedFolder.reason()}
  def slot_files(%__MODULE__{} = dirs, id) do
    case seed_entries(dirs, id) do
      {:ok, _zip, entries} ->
        files =
          for entry <- entries, not entry.directory, slot when is_integer(slot) <- [SeedFiles.slot_of(entry.name)] do
            %{name: entry.name, slot: slot, size: entry.size}
          end

        {:ok, Enum.sort_by(files, &{&1.slot, &1.name})}

      :none ->
        {:ok, []}

      {:error, _} = error ->
        error
    end
  end

  @doc "One of `slot_files/2`, to hand out; `:none` if it isn't one."
  @spec slot_file(t(), String.t(), String.t()) :: {:ok, SessionFile.t()} | :none | {:error, SharedFolder.reason()}
  def slot_file(%__MODULE__{} = dirs, id, name) do
    if SeedFiles.slot_of(name) == nil, do: :none, else: seed_entry(dirs, id, name)
  end

  defp seed_entry(dirs, id, name) do
    with {:ok, zip, entries} <- seed_entries(dirs, id) do
      if Enum.any?(entries, &(&1.name == name and not &1.directory)), do: {:ok, SessionFile.new(zip, name)}, else: :none
    end
  end

  # The session's seed zip and its entries; `:none` where its seed is none, or no zip
  defp seed_entries(dirs, id) do
    with zip when is_binary(zip) <- seed(dirs, id),
         true <- String.ends_with?(zip, ".zip"),
         {:ok, entries} <- SeedZip.entries(Path.dirname(zip), Path.basename(zip)) do
      {:ok, zip, entries}
    else
      {:error, _} = error -> error
      _ -> :none
    end
  end

  @doc """
  Deletes the session's files for good (`purge`), or moves them to `old/<id>-<time>/`; `false` if there are none. All
  of them: its seed, its save and the save's copies, what it was generated from, its room; in the database first (what
  is left there would be a session's again at the next start). Deleted without following a link Archipelago's user put
  there (`SharedFolder.delete_tree/1`).
  """
  @spec remove(t(), String.t(), boolean()) :: boolean()
  def remove(%__MODULE__{} = dirs, id, purge) do
    if SessionIds.valid?(id) do
      time = Calendar.strftime(NaiveDateTime.local_now(), "%Y%m%d-%H%M%S")
      old = "old/#{id}-#{time}"
      kept = KeptFiles.remove(dirs, id, purge, old)
      remove_folder(dir(dirs, id), if(purge, do: nil, else: Path.join(dirs.data_dir, old))) or kept
    else
      false
    end
  end

  # For good, or to `old`; `false`: there is none
  defp remove_folder(dir, old) do
    cond do
      not File.dir?(dir) ->
        false

      old == nil ->
        SharedFolder.delete_tree(dir) == :ok and not File.exists?(dir)

      true ->
        File.mkdir_p!(Path.dirname(old))
        File.rename!(dir, old)
        true
    end
  end

  @doc """
  Brings the files of before (one session at a time) into the per-session layout, once: the data directory's own seed
  with its save and room.json, and every finished session's `sessions/<seed>/`, go to `sessions/<id>/`. `id_of`: a
  seed's session ID, from the database. Nothing that is there already is overwritten.
  """
  @spec migrate(t(), (String.t() -> String.t())) :: :ok
  def migrate(%__MODULE__{data_dir: data_dir} = dirs, id_of) when is_function(id_of, 1) do
    seeds = data_dir |> files() |> Enum.filter(&SeedFiles.seed?/1)
    if seeds != [], do: migrate_current(dirs, seeds, id_of)

    # Who plays which slot comes from the admin panel now
    yaml = Path.join(data_dir, "session.yaml")

    if File.exists?(yaml) do
      old = Path.join(data_dir, "old")
      File.mkdir_p!(old)
      File.rename!(yaml, Path.join(old, "session.yaml"))
    end

    dirs
    |> root()
    |> files()
    |> Enum.filter(&finished_session?/1)
    |> Enum.each(&migrate_finished(dirs, &1, id_of))
  end

  defp migrate_current(%__MODULE__{data_dir: data_dir} = dirs, seeds, id_of) do
    newest = SeedFiles.newest_seed(data_dir) || hd(seeds)
    seed = SeedFiles.read_seed_name(Path.join(data_dir, "room.json")) || SeedFiles.seed_name_of(newest)
    target = dir(dirs, id_of.(seed))

    if File.exists?(target) do
      Logger.warning("Not moving the seed #{seed} into #{target}: it exists already")
    else
      File.mkdir_p!(target)

      data_dir
      |> files()
      |> Enum.filter(&current_file?/1)
      |> Enum.each(&File.rename!(&1, Path.join(target, Path.basename(&1))))

      Logger.info("Moved the seed #{seed} into #{target}")
    end
  end

  defp current_file?(path) do
    name = Path.basename(path)
    SeedFiles.seed?(name) or SeedFiles.save_file?(name) or name == "room.json"
  end

  # A finished session's directory of before: named by its seed (letters, digits, - and _), not by an ID
  defp finished_session?(path) do
    name = Path.basename(path)
    File.dir?(path) and not SessionIds.valid?(name) and String.match?(name, ~r/\A[A-Za-z0-9_-]{1,64}\z/)
  end

  defp migrate_finished(dirs, path, id_of) do
    target = dir(dirs, id_of.(Path.basename(path)))

    if File.exists?(target) do
      Logger.warning("Not moving #{path} to #{target}: it exists already")
    else
      File.rename!(path, target)
      Logger.info("Moved the finished session #{Path.basename(path)} to #{target}")
    end
  end

  defp files(dir) do
    if File.dir?(dir), do: dir |> File.ls!() |> Enum.map(&Path.join(dir, &1)), else: []
  end
end
