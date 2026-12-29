defmodule Randogeddon.Gateway.KeptFiles do
  @moduledoc """
  The sessions' files in the database (`Randogeddon.Core.Stores.SessionFiles`), which holds them: a session's folder is
  the working copy for Archipelago's programs. Kept are its seed, its completed spoiler log, what it was generated from,
  its room.json and its save (not serve.py's copies of it).

  What the gateway writes there it keeps right after (`keep/3`). At its start (`sync/1`) a file the database has is
  put into the folder where it is missing or differs; one only the folder has is taken into the database. So a
  `keep/3` that failed is made up for, and a file changed behind the gateway's back is put right.

  The save is MultiServer's to write: it is kept every few minutes while the game server runs and when it ended
  (`keep_save/2`). Before each start the newer one of the folder's and the database's counts (`ready/2`); a folder
  without one gets the database's, or the game server doesn't start: it would begin a new game. A save that is cut off
  or damaged never replaces the one in the database.
  """

  require Logger

  alias Randogeddon.Core.SessionIds
  alias Randogeddon.Core.Stores.SessionFiles
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SharedFolder

  @players "generation/players"
  @fixed ["spoiler.txt", "room.json", "generation/stages.json"]
  # The most one is read of: as a generated seed
  @max 2 * 1024 * 1024 * 1024
  # The most a save is, unpacked: its user's programs could write one that never ends
  @max_save 1024 * 1024 * 1024

  @doc """
  Session `id`'s files `names` (in its folder) into the database, all or none; `:all`: every one there is. One that
  can't be kept is logged: the folder has it, and the gateway's next start tries again.
  """
  @spec keep(SessionDirs.t(), String.t(), [String.t()] | :all) :: :ok
  def keep(dirs, id, names \\ :all)
  def keep(%SessionDirs{kept: false}, _id, _names), do: :ok

  def keep(%SessionDirs{} = dirs, id, names) do
    dir = SessionDirs.dir(dirs, id)
    names = if names == :all, do: in_folder(dir), else: names

    case SessionFiles.put(id, Enum.map(names, &{&1, reader(dir, &1)})) do
      :ok -> :ok
      {:error, reason} -> not_kept(id, inspect(reason))
    end
  rescue
    error -> not_kept(id, Exception.message(error))
  end

  defp not_kept(id, why),
    do: Logger.warning("#{id}'s files aren't in the database yet (tried again at the next start): #{why}")

  defp reader(dir, name), do: fn acc, fun -> SharedFolder.reduce(dir, name, @max, acc, fun) end

  # The names of the kept files in a session's folder; of several seeds the one it is served from
  defp in_folder(dir) do
    seed = SeedFiles.newest_seed(dir)
    players = dir |> SharedFolder.files(@players) |> Map.keys() |> Enum.sort() |> Enum.map(&"#{@players}/#{&1}")
    if(seed, do: [Path.basename(seed)], else: []) ++ Enum.filter(@fixed, &SharedFolder.file(dir, &1)) ++ players
  end

  @doc """
  Brings the folders and the database together (see above), at the gateway's start. A session that can't be is logged
  and stays as it is; so are all while the database doesn't answer.
  """
  @spec sync(SessionDirs.t()) :: :ok
  def sync(%SessionDirs{kept: false}), do: :ok

  def sync(%SessionDirs{} = dirs) do
    kept = SessionFiles.all()
    # A deleted session's (`old/<id>-<time>`) has no folder among the sessions'
    sessions = kept |> Map.keys() |> Enum.filter(&SessionIds.valid?/1)
    (sessions ++ SessionDirs.ids(dirs)) |> Enum.uniq() |> Enum.sort() |> Enum.each(&sync(dirs, &1, kept[&1] || %{}))
  rescue
    error -> Logger.warning("The sessions' files can't be compared with the database: #{Exception.message(error)}")
  end

  defp sync(dirs, id, kept) do
    dir = SessionDirs.dir(dirs, id)
    File.mkdir_p!(dir)
    # The save: below, by its time
    restored = for {name, %{modified: nil} = file} <- kept, hash(dir, name) != file.hash, do: restore(dir, id, name)
    _ = if restored != [], do: Logger.info("#{length(restored)} files of #{id} written anew from the database")

    missing = dir |> in_folder() |> Enum.reject(&(Map.has_key?(kept, &1) or (SeedFiles.seed?(&1) and seed?(kept))))

    if missing != [] do
      :ok = keep(dirs, id, missing)
      Logger.info("#{length(missing)} files of #{id} taken into the database")
    end

    with {:error, why} <- ready(dirs, id), do: Logger.warning("#{id}'s save: #{why}")
  rescue
    error -> Logger.warning("#{id}'s files can't be compared with the database: #{Exception.message(error)}")
  end

  # One seed per session: another one in the folder isn't taken beside it
  defp seed?(kept), do: Enum.any?(Map.keys(kept), &SeedFiles.seed?/1)

  defp hash(dir, name) do
    with %{} <- SharedFolder.file(dir, name),
         {:ok, hash} <- reader(dir, name).(:crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1)) do
      hash |> :crypto.hash_final() |> Base.encode16(case: :lower)
    else
      _none -> nil
    end
  end

  defp restore(dir, id, name) do
    _ = if String.starts_with?(name, "generation/"), do: :ok = SharedFolder.folder(dir, Path.dirname(name))
    copy = fn writer -> SessionFiles.reduce(id, name, nil, fn part, _acc -> writer.(part) end) end
    :ok = SharedFolder.write(dir, name, copy)
  end

  @doc """
  Session `id`'s save into the database, unless it has just this one. One that can't be kept, or is damaged, is logged;
  the database's stays.
  """
  @spec keep_save(SessionDirs.t(), String.t()) :: :ok
  def keep_save(%SessionDirs{kept: false}, _id), do: :ok

  def keep_save(%SessionDirs{} = dirs, id) do
    dir = SessionDirs.dir(dirs, id)

    with {:ok, name} <- save(dir), %{} = file <- SharedFolder.file(dir, name) do
      put_save(dir, id, name, file, SessionFiles.of(id)[name])
    else
      _none -> :ok
    end
  rescue
    error -> save_not_kept(id, Exception.message(error))
  end

  defp put_save(_dir, _id, _name, %{mtime: time, size: size}, %{modified: time, size: size}), do: :ok

  # The time as looked at before: one written meanwhile is newer and is kept the next time
  defp put_save(dir, id, name, file, _kept) do
    case SessionFiles.put(id, [{name, whole(reader(dir, name))}], file.mtime) do
      :ok -> :ok
      {:error, :damaged} -> save_not_kept(id, "#{name} is cut off or damaged")
      {:error, reason} -> save_not_kept(id, inspect(reason))
    end
  end

  defp save_not_kept(id, why), do: Logger.warning("#{id}'s save isn't kept, the database has the one before: #{why}")

  # `reader`, failing with `:damaged` at the end of what isn't a whole save: zlib's, with a checksum
  defp whole(reader) do
    fn acc, fun ->
      zlib = :zlib.open()

      try do
        :ok = :zlib.inflateInit(zlib)

        with {:ok, {acc, _size}} <-
               reader.({acc, 0}, fn piece, {acc, size} -> {fun.(piece, acc), size + unpacked(zlib, piece, size)} end) do
          :ok = :zlib.inflateEnd(zlib)
          {:ok, acc}
        end
      catch
        :error, :data_error -> {:error, :damaged}
        :throw, {__MODULE__, :too_large} -> {:error, :damaged}
      after
        :zlib.close(zlib)
      end
    end
  end

  # How much `piece` unpacks to
  defp unpacked(zlib, piece, before), do: unpacked(zlib, :zlib.safeInflate(zlib, piece), before, 0)

  defp unpacked(zlib, {more, output}, before, size) do
    size = size + IO.iodata_length(output)

    cond do
      before + size > @max_save -> throw({__MODULE__, :too_large})
      more == :continue -> unpacked(zlib, :zlib.safeInflate(zlib, []), before, size)
      true -> size
    end
  end

  @doc """
  Session `id`'s folder has the save it goes on with, before its game server starts: the newer one of the folder's
  (then kept) and the database's (then written there, an older one of the folder set aside as `<save>.older`). Why not,
  where the database doesn't say or its save can't be written: starting then could begin a new game.
  """
  @spec ready(SessionDirs.t(), String.t()) :: :ok | {:error, String.t()}
  def ready(%SessionDirs{kept: false}, _id), do: :ok

  def ready(%SessionDirs{} = dirs, id) do
    dir = SessionDirs.dir(dirs, id)

    case save(dir) do
      {:ok, name} -> newer(dirs, dir, id, name, SharedFolder.file(dir, name), SessionFiles.of(id)[name])
      :none -> :ok
    end
  rescue
    error -> {:error, "its save can't be compared with the database's: #{Exception.message(error)}"}
  end

  defp newer(_dirs, _dir, _id, _name, nil, nil), do: :ok
  defp newer(dirs, _dir, id, _name, %{}, nil), do: keep_save(dirs, id)
  defp newer(_dirs, dir, id, name, nil, %{}), do: put_back(dir, id, name)

  defp newer(dirs, dir, id, name, %{mtime: time}, kept) do
    cond do
      hash(dir, name) == kept.hash -> :ok
      time >= kept.modified -> keep_save(dirs, id)
      true -> replace(dir, id, name)
    end
  end

  defp replace(dir, id, name) do
    :ok = SharedFolder.move(dir, name, name <> ".older")
    put_back(dir, id, name)
  end

  defp put_back(dir, id, name) do
    :ok = restore(dir, id, name)
    Logger.info("#{id}'s save written anew from the database")
  end

  # The name of the save of the seed it is served from
  defp save(dir) do
    case SeedFiles.newest_seed(dir) do
      nil -> :none
      seed -> {:ok, SeedFiles.save_of(seed)}
    end
  end

  @doc """
  Session `id` is deleted: its files go from the database too (`purge`), or stay there under `kept_as`; whether it had
  any.
  """
  @spec remove(SessionDirs.t(), String.t(), boolean(), String.t()) :: boolean()
  def remove(%SessionDirs{kept: false}, _id, _purge, _kept_as), do: false
  def remove(_dirs, id, true, _kept_as), do: SessionFiles.delete(id)
  def remove(_dirs, id, false, kept_as), do: SessionFiles.rename(id, kept_as)
end
