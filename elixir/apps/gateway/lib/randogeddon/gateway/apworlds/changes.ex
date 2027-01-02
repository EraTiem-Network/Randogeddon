defmodule Randogeddon.Gateway.Apworlds.Changes do
  @moduledoc """
  The APWorld library's changes, made by their caller while it holds the library alone
  (`Randogeddon.Gateway.Apworlds.alone/2`).

  An upload's files go in together (the release lists its games once for all of them). Each is named after the world
  inside it (Archipelago imports it by its file name, which must be the world's folder). A game the release brings
  itself is refused (its own world always wins), and so is one an APWorld put on the server by hand brings; a file of
  the same name, or another uploaded file of the same game, is only replaced with `replace` (else its answer names it,
  and it isn't taken). A file that brings no game (it doesn't load, or the release can't list its games with it) is
  refused: what was there before (and the file it replaced) is put back, the release is listed again without it, and
  its answer says why. So is one the database doesn't take (`Randogeddon.Gateway.KeptLibrary`). One answer per file, in
  their order. What is replaced is kept for the sessions generated with it (`Randogeddon.Gateway.Apworlds.Versions`).
  """

  require Logger

  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldResults
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Apworlds.Library
  alias Randogeddon.Gateway.Apworlds.Versions
  alias Randogeddon.Gateway.ApworldZip
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.KeptLibrary
  alias Randogeddon.Gateway.LogSecrets

  # The largest APWorld accepted; the big ones (with their own libraries) are a few MB
  @max_apworld_bytes 64 * 1024 * 1024

  @typedoc """
  A file to store in a release's library (`store`, given the library's folder), and the uploaded file of the same
  game it replaces.
  """
  @type change :: %{name: String.t(), replacing: String.t() | nil, store: (Path.t() -> any())}

  @doc "Adds uploaded APWorlds to the release's library, together; why not where the release isn't the gateway's."
  @spec upload(GenServer.server(), ApworldUpload.t()) :: {:ok, ApworldResults.t()} | {:error, String.t()}
  def upload(server, %ApworldUpload{} = upload) do
    config = Apworlds.config(server)
    _ = config.before_change.()

    with :ok <- Library.require_release(config, upload.release) do
      start = %{answers: %{}, taken: [], games: %{}}

      looked =
        upload.files
        |> Enum.with_index()
        |> Enum.reduce(start, fn {file, i}, acc -> look(server, config, upload, {file, i}, acc) end)

      taken = Enum.reverse(looked.taken)
      changed = if taken == [], do: [], else: change(server, config, upload.release, Enum.map(taken, &elem(&1, 1)))
      answers = taken |> Enum.map(&elem(&1, 0)) |> Enum.zip(changed) |> Map.new() |> Map.merge(looked.answers)
      {:ok, %ApworldResults{results: Enum.map(0..(length(upload.files) - 1)//1, &Map.fetch!(answers, &1))}}
    end
  end

  # One file of an upload: its answer now (refused, a conflict), or taken to be stored with the others
  defp look(server, config, upload, {file, i}, acc) do
    # Its name as given, until the world inside names it
    given =
      case ApworldZip.name(file.file_name) do
        {:ok, name} -> name
        {:error, _why} -> file.file_name
      end

    case checked(server, config, upload, file, given, acc) do
      {:take, name, game, change} ->
        games = if game, do: Map.put(acc.games, game, name), else: acc.games
        %{acc | taken: [{i, change} | acc.taken], games: games}

      {:answer, result} ->
        %{acc | answers: Map.put(acc.answers, i, result)}
    end
  end

  defp checked(server, config, upload, file, given, acc) do
    with {:ok, bytes} <- decoded(file.base64, given),
         {:ok, look} <- looked_at(bytes, given),
         name = "#{look.world}.apworld",
         game = look.manifest && look.manifest.game,
         :ok <- once(name, game, acc),
         {:ok, owner} <- owner(server, config, upload.release, game, name) do
      same_file = File.exists?(Path.join([config.library, upload.release, name]))
      other = owner && owner.apworld

      if not upload.replace and (same_file or other != nil) do
        conflict = ApworldResults.conflict(same_file: same_file, game: if(other, do: game), other_file: other)
        {:answer, ApworldResults.result(name, conflict: conflict)}
      else
        {:take, name, game, %{name: name, replacing: other, store: &store(&1, name, bytes)}}
      end
    else
      {:refused, shown, why} -> {:answer, ApworldResults.result(shown, error: why)}
    end
  end

  defp store(dir, name, bytes) do
    File.write!(Path.join(dir, name), bytes)
    _ = File.rm(Path.join(dir, name <> ".from"))
    :ok
  end

  defp decoded(base64, given) do
    case Base.decode64(base64, padding: false) do
      {:ok, bytes} when byte_size(bytes) > @max_apworld_bytes ->
        {:refused, given, "#{given} is larger than #{div(@max_apworld_bytes, 1024 * 1024)} MB"}

      {:ok, bytes} ->
        {:ok, bytes}

      :error ->
        {:refused, given, "#{given}: not base64"}
    end
  end

  defp looked_at(bytes, given) do
    case ApworldZip.look_at(bytes) do
      %{problem: nil} = look -> {:ok, look}
      %{problem: problem} -> {:refused, given, "#{given}: #{problem}"}
    end
  end

  # Two of this upload with the same world or game: the first one counts
  defp once(name, game, acc) do
    cond do
      Enum.any?(acc.taken, fn {_i, change} -> change.name == name end) ->
        {:refused, name, "#{name} is in this upload twice"}

      game != nil and Map.has_key?(acc.games, game) ->
        {:refused, name, "#{name} brings #{game}, as #{acc.games[game]} in this upload does"}

      true ->
        :ok
    end
  end

  # Where the game comes from besides this file: refused where the release or a hand-placed file brings it
  defp owner(_server, _config, _release, nil, _name), do: {:ok, nil}

  defp owner(server, config, release, game, name) do
    case owner_of(server, config, release, game, name) do
      %{source: :bundled} ->
        {:refused, name,
         "#{name}: Archipelago #{release} brings #{game} itself, and its own world wins over an APWorld"}

      %{source: :manual, apworld: apworld} ->
        {:refused, name, "#{name}: #{game} comes from #{apworld}, put on the server by hand (custom_worlds/)"}

      owner ->
        {:ok, owner}
    end
  end

  # Where `game` comes from in `release`, besides `name`: the release itself, an uploaded or a hand-placed file (by
  # their manifests, else by the release's list of games)
  defp owner_of(server, config, release, game, name) do
    case listed(server, release, game) do
      %{source: :bundled} = listed -> listed
      listed -> file_owner(server, config, release, game, name) || other_listed(listed, name)
    end
  end

  defp listed(server, release, game) do
    case Apworlds.release(server, release) do
      {:ok, info} -> Enum.find(info.games, &(&1.game == game))
      {:error, _why} -> nil
    end
  end

  # An uploaded file first, then a hand-placed one not also uploaded
  defp file_owner(server, config, release, game, name) do
    uploads = Library.uploads(config, release)
    upload_names = MapSet.new(uploads, &Path.basename/1)

    cond do
      uploaded = Enum.find(uploads, &brings?(server, &1, game, name)) ->
        %{game: game, source: :uploaded, apworld: Path.basename(uploaded), module: nil, needs_file: nil}

      hand = Enum.find(Library.manual_files(config), &hand_brings?(server, &1, game, name, upload_names)) ->
        %{game: game, source: :manual, apworld: Path.basename(hand), module: nil, needs_file: nil}

      true ->
        nil
    end
  end

  defp other_listed(%{apworld: apworld} = listed, name) when apworld != name, do: listed
  defp other_listed(_listed, _name), do: nil

  defp brings?(server, file, game, name) do
    Path.basename(file) != name and match?(%{game: ^game}, Apworlds.manifest(server, file))
  end

  defp hand_brings?(server, file, game, name, upload_names) do
    not MapSet.member?(upload_names, Path.basename(file)) and brings?(server, file, game, name)
  end

  @doc "Copies an APWorld of another release's library to the asked one's, marked as from there (untested)."
  @spec try_with(GenServer.server(), ApworldTry.t()) :: {:ok, ApworldResults.result()} | {:error, String.t()}
  def try_with(server, %ApworldTry{} = request) do
    config = Apworlds.config(server)
    _ = config.before_change.()

    with :ok <- Library.require_release(config, request.release),
         {:ok, name} <- ApworldZip.name(request.file),
         {:ok, source} <- tried(config, request, name) do
      store = fn dir ->
        File.cp!(source, Path.join(dir, name))
        File.write!(Path.join(dir, name <> ".from"), request.from)
      end

      [result] = change(server, config, request.release, [%{name: name, replacing: nil, store: store}])
      {:ok, result}
    end
  end

  defp tried(config, request, name) do
    source = Path.join([config.library, request.from, name])

    if request.from != request.release and request.from in Archipelago.versions(config.ap_root) and
         File.exists?(source) do
      {:ok, source}
    else
      {:error, "#{name} is not in the library of Archipelago #{request.from}"}
    end
  end

  @doc "Takes uploaded files out of a release's library, together; it lists its games again at once."
  @spec remove(GenServer.server(), ApworldRemoval.t()) :: :ok | {:error, String.t()}
  def remove(server, %ApworldRemoval{} = removal) do
    config = Apworlds.config(server)
    _ = config.before_change.()
    dir = Path.join(config.library, removal.release)

    with :ok <- Library.require_release(config, removal.release),
         {:ok, names} <- names(removal.files),
         :ok <- all_there(dir, names, removal.release),
         :ok <- Apworlds.alone(server, fn -> take_out(server, config, removal, names) end) do
      if names != [] do
        _ = changed(config, removal.release)
        Logger.info("Removed #{Enum.join(names, ", ")} from the library of Archipelago #{removal.release}")
      end

      :ok
    end
  end

  defp take_out(server, config, %{release: release, versions: versions}, names) do
    used = config.used.()

    with :ok <- unused(config, release, versions, used),
         :ok <- Versions.drop(config, release, versions),
         do: take_out_files(server, config, release, names, used)
  end

  defp unused(config, release, hashes, used) do
    case Enum.find(Versions.all(config, release), &(&1.hash in hashes and Map.get(used, &1.hash, []) != [])) do
      nil -> :ok
      kept -> {:error, "#{kept.file} is used by #{used |> Map.fetch!(kept.hash) |> Enum.sort() |> Enum.join(", ")}"}
    end
  end

  defp take_out_files(_server, _config, _release, [], _used), do: :ok

  defp take_out_files(server, config, release, names, used) do
    dir = Path.join(config.library, release)

    with :ok <- keep_used(config, release, names, used),
         :ok <- dropped(config, release, names) do
      Enum.each(names, &drop_file(dir, &1))
      :ok = Apworlds.forget(server, release)
      # Listed again at once (it brings custom_worlds/ up to date): a generation needn't wait for that later
      _ = Apworlds.put_listed(server, release, Library.list(config, release))
      :ok
    end
  end

  # A session generated with it goes on with it
  defp keep_used(config, release, names, used) do
    Enum.reduce_while(names, :ok, fn name, :ok ->
      bytes = [config.library, release, name] |> Path.join() |> File.read!()

      case Map.has_key?(used, Versions.hash(bytes)) && Versions.keep(config, release, name, bytes) do
        {:error, _why} = error -> {:halt, error}
        _unused_or_kept -> {:cont, :ok}
      end
    end)
  end

  # From the database first: a file only the folder has would be taken into it again
  defp dropped(%{kept: false}, _release, _names), do: :ok

  defp dropped(_config, release, names) do
    with {:error, why} <- KeptLibrary.drop_apworlds(release, with_markers(names)),
         do: {:error, "#{Enum.join(names, ", ")} can't be removed: #{why}"}
  end

  defp with_markers(names), do: Enum.flat_map(names, &[&1, &1 <> ".from"])

  defp drop_file(dir, name) do
    _ = File.rm(Path.join(dir, name))
    _ = File.rm(Path.join(dir, name <> ".from"))
    :ok
  end

  defp names(files) do
    Enum.reduce_while(files, {:ok, []}, fn file, {:ok, names} ->
      case ApworldZip.name(file) do
        {:ok, name} -> {:cont, {:ok, if(name in names, do: names, else: names ++ [name])}}
        {:error, _why} = error -> {:halt, error}
      end
    end)
  end

  defp all_there(dir, names, release) do
    case Enum.find(names, &(not File.exists?(Path.join(dir, &1)))) do
      nil -> :ok
      missing -> {:error, "#{missing} is not in the library of Archipelago #{release}"}
    end
  end

  # Stores the changes and lists the release's games once; one answer per change, in their order. Then the release's
  # library changed (the gateway starts its zygotes again)
  defp change(server, config, release, changes) do
    results = changed_alone(server, config, release, changes)
    _ = changed(config, release)
    results
  end

  # Told after a change, whatever came of it: what it calls failing is logged, the change stays
  defp changed(config, release) do
    config.after_change.(release)
  rescue
    error -> Logger.warning("After the library of Archipelago #{release} changed: #{Exception.message(error)}")
  end

  # The changes, made while holding the library alone
  defp changed_alone(server, config, release, changes) do
    Apworlds.alone(server, fn ->
      dir = Path.join(config.library, release)
      File.mkdir_p!(dir)
      saved = Enum.map(changes, &saved(dir, &1))
      Enum.each(changes, &apply_change(dir, &1))
      # A game's locations may be others now
      :ok = Apworlds.forget(server, release)
      info = Library.list(config, release)
      results = changes |> Enum.map(&result(&1, info)) |> versions_kept(config, release, saved)
      results = kept(config, release, changes, results)
      refused = for {result, i} <- Enum.with_index(results), result.error != nil, do: i
      Enum.each(refused, fn i -> saved |> Enum.at(i) |> Enum.each(&restore/1) end)
      info = if refused == [], do: info, else: Library.list(config, release)
      _ = Apworlds.put_listed(server, release, info)
      log(changes, results, release)
      results
    end)
  end

  # What the accepted changes replace, kept first: what can't be refuses the change
  defp versions_kept(results, config, release, saved) do
    for {result, files} <- Enum.zip(results, saved) do
      case result.error == nil && keep_replaced(config, release, files) do
        {:error, why} -> ApworldResults.result(result.file, error: why)
        _kept_or_refused -> result
      end
    end
  end

  defp keep_replaced(config, release, files) do
    files
    |> Enum.reject(fn {path, bytes, _from} -> bytes == nil or read(path) == bytes end)
    |> Enum.find_value(:ok, fn {path, bytes, _from} ->
      with :ok <- Versions.keep(config, release, Path.basename(path), bytes), do: nil
    end)
  end

  # The accepted changes into the database, together; else they are refused too
  defp kept(%{kept: false}, _release, _changes, results), do: results

  defp kept(config, release, changes, results) do
    accepted = for {change, %{error: nil}} <- Enum.zip(changes, results), do: change
    names = accepted |> Enum.flat_map(&[&1.name | List.wrap(&1.replacing)]) |> with_markers() |> Enum.uniq()

    case KeptLibrary.keep_apworlds(config.library, release, names) do
      :ok -> results
      {:error, why} -> Enum.map(results, &if(&1.error, do: &1, else: ApworldResults.result(&1.file, error: why)))
    end
  end

  defp apply_change(dir, change) do
    :ok = drop_replaced(dir, change.replacing)
    change.store.(dir)
  end

  # Another file of the same game goes (a file already gone is fine)
  defp drop_replaced(_dir, nil), do: :ok

  defp drop_replaced(dir, replacing) do
    _ = File.rm(Path.join(dir, replacing))
    _ = File.rm(Path.join(dir, replacing <> ".from"))
    :ok
  end

  defp result(change, info) do
    games = for game <- info.games, game.apworld == change.name, do: game.game
    stem = String.replace_suffix(change.name, ".apworld", "")
    failed = Enum.find(info.failed, &(&1.name == stem or String.contains?(&1.reason, change.name)))
    error = (failed && failed.reason) || info.error || if(games == [], do: "No game loaded from it")

    if error == nil do
      ApworldResults.result(change.name, games: games)
    else
      ApworldResults.result(change.name, error: error)
    end
  end

  # A library file as it was (`nil`: not there), with its origin marker, to put back
  defp saved(dir, change) do
    files = [change.name | if(change.replacing, do: [change.replacing], else: [])]
    Enum.map(files, &save(Path.join(dir, &1)))
  end

  defp save(file), do: {file, read(file), read(file <> ".from")}

  defp read(file) do
    case File.read(file) do
      {:ok, bytes} -> bytes
      {:error, _reason} -> nil
    end
  end

  defp restore({file, bytes, from}) do
    put_back(file, bytes)
    put_back(file <> ".from", from)
  end

  defp put_back(file, nil) do
    _ = File.rm(file)
    :ok
  end

  defp put_back(file, bytes), do: File.write!(file, bytes)

  defp log(changes, results, release) do
    changes
    |> Enum.zip(results)
    |> Enum.each(fn
      {change, %{error: nil}} ->
        instead = if change.replacing, do: ", instead of #{change.replacing}", else: ""
        Logger.info("Added #{change.name} to the library of Archipelago #{release}#{instead}")

      {change, %{error: error}} ->
        Logger.warning("Refused #{change.name} for Archipelago #{release}: #{LogSecrets.one_line(error)}")
    end)
  end
end
