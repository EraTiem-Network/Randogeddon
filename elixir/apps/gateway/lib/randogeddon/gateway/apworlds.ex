defmodule Randogeddon.Gateway.Apworlds do
  @moduledoc """
  The APWorlds of each Archipelago release: the ones uploaded in the admin panel (a library per release, under
  `library`, e.g. `<data>/apworlds/0.6.8/`) and the ones put by hand into the server's `custom_worlds/` (`manual`, for
  every release). Before a release lists its games or generates, its own `custom_worlds/` directory is made of exactly
  these (`Randogeddon.Gateway.Apworlds.Library`). The changes (an upload, a try, a removal) are
  `Randogeddon.Gateway.Apworlds.Changes`'.

  **Holding.** One change at a time; a generation holds the release meanwhile (`holding/3`): several run at once,
  with its `custom_worlds/` as it is (only the first brings it up to date: the others' Generate.py read it); a change
  of the library waits for them all, and holds off new ones until it is done. This process keeps the holds (who waits,
  in the order they came, and who holds: its end, also by a crash, gives its hold back) and what is known (each
  release's games and guides, read once and again after a change; each game's locations; the library files' manifests, read again
  once a file changed); the work (copying, `list_games.py`) is done in the caller's process, while it holds.

  **The generator's seam.** It implements `Randogeddon.Gateway.Generator.Apworlds` on the process registered under
  this module's name (`name: Randogeddon.Gateway.Apworlds`): the generator is given `apworlds:
  Randogeddon.Gateway.Apworlds` then. Every function of its own takes the process first.

  Options (`start_link/1`): `ap_root`, `library` (required), `versions` (the replaced ones, default beside `library`),
  `used` (the sessions by the SHA-256 of an APWorld they were generated with, default none), `manual` (`CUSTOM_WORLDS`;
  `nil`: none), `python` (`python`), `user` (Archipelago's; default the application's `:process_user`), `temp_parent` (`ProcessTemp`'s),
  `list_time` (ms a listing may take: 3 minutes), `kept` (the uploads in the database too, default not:
  `Randogeddon.Gateway.KeptLibrary`), `before_change` (called before the library changes: the
  generator's `yield_background`, so a long background run makes way), `after_change` (called with the release
  whose library changed, once its `custom_worlds/` is as the change left it: the gateway starts that release's zygotes
  again, which hold the worlds as they were when they started), `name`. The gateway's start
  (`Randogeddon.Gateway.Running`) wires it, with `sync_all/1` at the start.
  """

  use GenServer

  require Logger

  @behaviour Randogeddon.Gateway.Generator.Apworlds

  alias Randogeddon.Core.Models.ApworldFile
  alias Randogeddon.Core.Models.ApworldRemoval
  alias Randogeddon.Core.Models.ApworldResults
  alias Randogeddon.Core.Models.ApworldTry
  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Core.Models.ArchipelagoInfo
  alias Randogeddon.Core.Models.ReleaseInfo
  alias Randogeddon.Gateway.Apworlds.Changes
  alias Randogeddon.Gateway.Apworlds.Library
  alias Randogeddon.Gateway.Apworlds.Versions
  alias Randogeddon.Gateway.ApworldZip
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.KeptLibrary
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.WorldHashes

  # How long list_games.py may take (it loads every world of a release)
  @list_time 3 * 60_000
  # How long a question may wait for this process (never for a hold: that waits as long as the generations run)
  @call_timeout 60_000

  defmodule Error do
    @moduledoc """
    A hold of a release the gateway doesn't have (raised by `holding/3`).
    """
    defexception [:message]
  end

  @typedoc "`start_link/1`'s options."
  @type option ::
          {:ap_root, Path.t()}
          | {:library, Path.t()}
          | {:versions, Path.t()}
          | {:used, (-> %{optional(String.t()) => [String.t()]})}
          | {:manual, Path.t() | nil}
          | {:python, String.t()}
          | {:user, Randogeddon.Gateway.ProcessUser.t() | nil}
          | {:temp_parent, Path.t()}
          | {:list_time, pos_integer()}
          | {:kept, boolean()}
          | {:before_change, (-> any())}
          | {:after_change, (String.t() -> any())}
          | {:name, GenServer.name()}

  @doc "The library's process."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  # The generator's seam, on the process registered under this module's name

  @impl true
  @spec release(String.t()) :: ReleaseInfo.t()
  def release(version) do
    case release(__MODULE__, version) do
      {:ok, release} -> release
      {:error, why} -> %ReleaseInfo{version: version, error: why}
    end
  end

  @impl true
  @spec file_of(String.t(), String.t()) :: Path.t() | nil
  def file_of(version, file), do: file_of(__MODULE__, version, file)

  @impl true
  @spec files() :: [ApworldFile.t()]
  def files, do: files(__MODULE__)

  @impl true
  @spec holding(String.t(), (-> result)) :: result when result: term()
  def holding(version, fun), do: holding(__MODULE__, version, fun)

  @impl true
  @spec version_of(String.t(), String.t()) :: Path.t() | nil
  def version_of(version, hash), do: __MODULE__ |> config() |> Versions.path_of(version, hash)

  @impl true
  @spec lay_out(String.t(), [Path.t()], Path.t()) :: :ok
  def lay_out(version, paths, folder),
    do: __MODULE__ |> config() |> Versions.lay_out(version, paths, folder, &manifest(__MODULE__, &1))

  # The library's own functions

  @doc "Every release with its games (the first listing of a release takes seconds), and the libraries."
  @spec info(GenServer.server()) :: ArchipelagoInfo.t()
  def info(server) do
    releases =
      server
      |> config()
      |> Map.fetch!(:ap_root)
      |> Archipelago.versions()
      |> Enum.map(fn version ->
        case release(server, version) do
          {:ok, release} -> release
          {:error, why} -> %ReleaseInfo{version: version, error: why}
        end
      end)

    %ArchipelagoInfo{releases: releases, apworlds: files(server), versions: versions(server)}
  end

  # The replaced APWorlds still kept, with the sessions that use them
  defp versions(server) do
    config = config(server)
    used = config.used.()

    config.ap_root
    |> Archipelago.versions()
    |> Enum.flat_map(&Versions.listed(config, &1, used, fn path -> manifest(server, path) end))
  end

  @doc """
  Release `version`'s games: listed once (seconds: it loads every world), then known until the library changes; why
  not where the gateway doesn't have it.
  """
  @spec release(GenServer.server(), String.t()) :: {:ok, ReleaseInfo.t()} | {:error, String.t()}
  def release(server, version) do
    # Listed already: no wait for the generations that run
    case GenServer.call(server, {:listed, version}, @call_timeout) do
      %ReleaseInfo{} = release -> {:ok, release}
      nil -> list_release(server, version)
    end
  end

  defp list_release(server, version) do
    config = config(server)

    with :ok <- Library.require_release(config, version) do
      {:ok, alone(server, fn -> listed_or_list(server, config, version) end)}
    end
  end

  defp listed_or_list(server, config, version) do
    case GenServer.call(server, {:listed, version}, @call_timeout) do
      nil -> put_listed(server, version, Library.list(config, version))
      release -> release
    end
  end

  @doc """
  Runs `fun` (Generate.py) with the release's `custom_worlds/` up to date and unchanged meanwhile: its result. Raises
  `Randogeddon.Gateway.Apworlds.Error` for a release the gateway doesn't have.
  """
  @spec holding(GenServer.server(), String.t(), (-> result)) :: result when result: term()
  def holding(server, version, fun) do
    config = config(server)

    case Library.require_release(config, version) do
      :ok -> :ok
      {:error, why} -> raise Error, message: why
    end

    token =
      case GenServer.call(server, {:acquire, {:shared, version}}, :infinity) do
        {:ok, token, :ready} -> token
        {:ok, token, :sync} -> synced(server, config, version, token)
      end

    try do
      fun.()
    after
      unlock(server, token)
    end
  end

  # The first hold of a release brings its custom_worlds/ up to date, before it holds with the others
  defp synced(server, config, version, token) do
    Library.sync!(config, version)
    :ok = GenServer.call(server, {:synced, token, true}, @call_timeout)
    token
  rescue
    e ->
      :ok = GenServer.call(server, {:synced, token, false}, @call_timeout)
      reraise e, __STACKTRACE__
  end

  @doc """
  Runs `fun` alone: a change of the library or of a release's `custom_worlds/`, once no Generate.py runs with them;
  new holds wait until it is done. Its result.
  """
  @spec alone(GenServer.server(), (-> result)) :: result when result: term()
  def alone(server, fun) do
    {:ok, token, :ready} = GenServer.call(server, {:acquire, :exclusive}, :infinity)

    try do
      fun.()
    after
      unlock(server, token)
    end
  end

  defp unlock(server, token), do: :ok = GenServer.call(server, {:unlock, token}, @call_timeout)

  @doc """
  The library as the database has it, then every release's `custom_worlds/` up to date (at the start, for MultiServer);
  one that fails is logged.
  """
  @spec sync_all(GenServer.server()) :: :ok
  def sync_all(server) do
    config = config(server)

    alone(server, fn ->
      if config.kept do
        KeptLibrary.sync_apworlds(config.library)
        KeptLibrary.sync_apworlds(config.versions, Versions.parent())
      end

      Enum.each(Archipelago.versions(config.ap_root), &synced_logged(config, &1))
    end)
  end

  defp synced_logged(config, version) do
    Library.sync!(config, version)
  rescue
    e -> Logger.warning("custom_worlds of #{version}: #{Exception.message(e)}")
  end

  @doc "The library of every release, and the hand-placed files (listed under each release), with their manifests."
  @spec files(GenServer.server()) :: [ApworldFile.t()]
  def files(server) do
    config = config(server)
    Enum.flat_map(Archipelago.versions(config.ap_root), &release_files(server, config, &1))
  end

  defp release_files(server, config, version) do
    uploaded =
      Enum.map(Library.uploads(config, version), fn file ->
        apworld_file(server, file, version, :uploaded, Library.origin(file))
      end)

    names = MapSet.new(uploaded, & &1.file)

    hand =
      config
      |> Library.manual_files()
      |> Enum.reject(&MapSet.member?(names, Path.basename(&1)))
      |> Enum.map(&apworld_file(server, &1, version, :manual, nil))

    uploaded ++ hand
  end

  defp apworld_file(server, path, version, source, from) do
    size =
      case File.stat(path) do
        {:ok, %File.Stat{size: size}} -> size
        {:error, _reason} -> 0
      end

    file = %ApworldFile{file: Path.basename(path), release: version, source: source, from: from, size: size}

    case manifest(server, path) do
      nil -> file
      manifest -> %{file | game: manifest.game, version: manifest.version, minimum_ap: manifest.minimum_ap}
    end
  end

  @doc "The library's file `name` for `version` (uploaded, else put by hand); `nil`: none."
  @spec file_of(GenServer.server(), String.t(), String.t()) :: Path.t() | nil
  def file_of(server, version, name), do: server |> config() |> Library.file_of(version, name)

  @doc """
  What a seed's state keeps of the APWorld `name` for `version` now: its file's SHA-256, or of the World Locks or
  Lockageddon the image brings (`WorldHashes`) its own hash; `nil`: there is none.
  """
  @spec hash_of(GenServer.server(), String.t(), String.t()) :: String.t() | nil
  def hash_of(server, version, name) do
    config = config(server)

    case Archipelago.home(config.ap_root, version) do
      {:ok, home} -> WorldHashes.hash_of(home, name, &Library.file_of(config, version, &1))
      {:error, _why} -> nil
    end
  end

  @doc "Takes uploaded APWorlds into a release's library (`Randogeddon.Gateway.Apworlds.Changes.upload/2`)."
  @spec upload(GenServer.server(), ApworldUpload.t()) :: {:ok, ApworldResults.t()} | {:error, String.t()}
  def upload(server, %ApworldUpload{} = upload), do: Changes.upload(server, upload)

  @doc "Copies an APWorld of another release's library to a release's (`Changes.try_with/2`)."
  @spec try_with(GenServer.server(), ApworldTry.t()) :: {:ok, ApworldResults.result()} | {:error, String.t()}
  def try_with(server, %ApworldTry{} = request), do: Changes.try_with(server, request)

  @doc "Takes uploaded files out of a release's library (`Changes.remove/2`)."
  @spec remove(GenServer.server(), ApworldRemoval.t()) :: :ok | {:error, String.t()}
  def remove(server, %ApworldRemoval{} = removal), do: Changes.remove(server, removal)

  @doc """
  `game`'s locations in release `version` (Archipelago's name of each, to its ID), from list_games.py `--locations`;
  read with the release's `custom_worlds/` as it is (`holding/3`), kept until the library changes. Why there are none
  (no such game, Python failed).
  """
  @spec locations(GenServer.server(), String.t(), String.t()) ::
          {:ok, %{optional(String.t()) => integer()}} | {:error, String.t()}
  def locations(server, version, game) do
    config = config(server)

    with :ok <- Library.require_release(config, version),
         nil <- GenServer.call(server, {:locations, version, game}, @call_timeout),
         {:ok, locations} <- holding(server, version, fn -> Library.read_locations(config, version, game) end) do
      :ok = GenServer.call(server, {:put_locations, version, game, locations}, @call_timeout)
      {:ok, locations}
    else
      %{} = locations -> {:ok, locations}
      {:error, _why} = error -> error
    end
  end

  @doc """
  The guides of release `version`'s games (`Library.read_guides/2`), read once (it takes many seconds: who else asks
  meanwhile waits for the same), kept until the library changes.
  """
  @spec guides(GenServer.server(), String.t()) ::
          {:ok, %{optional(String.t()) => String.t()}} | {:error, String.t()}
  def guides(server, version) do
    config = config(server)

    with :ok <- Library.require_release(config, version),
         nil <- GenServer.call(server, {:guides, version}, @call_timeout) do
      # One reads, the others find what it kept
      :global.trans({{__MODULE__, config.library, version}, self()}, fn -> read_guides(server, config, version) end)
    else
      %{} = guides -> {:ok, guides}
      {:error, _why} = error -> error
    end
  end

  defp read_guides(server, config, version) do
    with nil <- GenServer.call(server, {:guides, version}, @call_timeout),
         {:ok, guides} <- holding(server, version, fn -> kept_guides(server, config, version) end) do
      {:ok, guides}
    else
      %{} = guides -> {:ok, guides}
      {:error, _why} = error -> error
    end
  end

  # Kept while the release is held: a change of the library comes after, and forgets them
  defp kept_guides(server, config, version) do
    with {:ok, guides} <- Library.read_guides(config, version) do
      :ok = GenServer.call(server, {:put_guides, version, guides}, @call_timeout)
      {:ok, guides}
    end
  end

  @doc false
  # The library's settings (`Randogeddon.Gateway.Apworlds.Library.config/0` and `before_change`), for its callers
  @spec config(GenServer.server()) :: map()
  def config(server), do: GenServer.call(server, :config, @call_timeout)

  @doc false
  # A release's games as listed now: kept (while holding it alone)
  @spec put_listed(GenServer.server(), String.t(), ReleaseInfo.t()) :: ReleaseInfo.t()
  def put_listed(server, version, release) do
    :ok = GenServer.call(server, {:put_listed, version, release}, @call_timeout)
    release
  end

  @doc false
  # A release's games, guides and locations to be read again (its library changes)
  @spec forget(GenServer.server(), String.t()) :: :ok
  def forget(server, version), do: GenServer.call(server, {:forget, version}, @call_timeout)

  @doc false
  # A library file's manifest, read again only once the file changed (by size and modification time)
  @spec manifest(GenServer.server(), Path.t()) :: ApworldZip.Manifest.t() | nil
  def manifest(server, path), do: GenServer.call(server, {:manifest, path}, @call_timeout)

  # The process

  @impl true
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    config = %{
      ap_root: Keyword.fetch!(opts, :ap_root),
      library: Keyword.fetch!(opts, :library),
      versions: Keyword.get_lazy(opts, :versions, fn -> Path.join(Path.dirname(opts[:library]), Versions.parent()) end),
      used: Keyword.get(opts, :used, fn -> %{} end),
      manual: Keyword.get(opts, :manual),
      python: Keyword.get(opts, :python, "python"),
      user: Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end),
      temp_parent: Keyword.get_lazy(opts, :temp_parent, &ProcessTemp.default_parent/0),
      list_time: Keyword.get(opts, :list_time, @list_time),
      kept: Keyword.get(opts, :kept, false),
      before_change: Keyword.get(opts, :before_change, fn -> :ok end),
      after_change: Keyword.get(opts, :after_change, fn _release -> :ok end)
    }

    state = %{
      config: config,
      listed: %{},
      guides: %{},
      locations: %{},
      manifests: %{},
      running: %{},
      holders: %{},
      exclusive: nil,
      queue: :queue.new()
    }

    {:ok, state}
  end

  @impl true
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call(:config, _from, state), do: {:reply, state.config, state}
  def handle_call({:listed, version}, _from, state), do: {:reply, Map.get(state.listed, version), state}

  def handle_call({:put_listed, version, release}, _from, state) do
    {:reply, :ok, %{state | listed: Map.put(state.listed, version, release)}}
  end

  def handle_call({:forget, version}, _from, state) do
    locations = Map.reject(state.locations, fn {{release, _game}, _table} -> release == version end)
    guides = Map.delete(state.guides, version)
    {:reply, :ok, %{state | listed: Map.delete(state.listed, version), guides: guides, locations: locations}}
  end

  def handle_call({:guides, version}, _from, state), do: {:reply, Map.get(state.guides, version), state}

  def handle_call({:put_guides, version, guides}, _from, state) do
    {:reply, :ok, %{state | guides: Map.put(state.guides, version, guides)}}
  end

  def handle_call({:locations, version, game}, _from, state) do
    {:reply, Map.get(state.locations, {version, game}), state}
  end

  def handle_call({:put_locations, version, game, table}, _from, state) do
    {:reply, :ok, %{state | locations: Map.put(state.locations, {version, game}, table)}}
  end

  def handle_call({:manifest, path}, _from, state) do
    {manifest, manifests} = manifest_of(path, state.manifests)
    {:reply, manifest, %{state | manifests: manifests}}
  end

  def handle_call({:acquire, kind}, {pid, _tag} = from, state) do
    ref = Process.monitor(pid)
    {:noreply, grant(%{state | queue: :queue.in({ref, from, kind}, state.queue)})}
  end

  def handle_call({:synced, ref, done}, _from, state), do: {:reply, :ok, grant(synced_hold(state, ref, done))}
  def handle_call({:unlock, ref}, _from, state), do: {:reply, :ok, grant(released(state, ref))}

  @impl true
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
    queue = :queue.filter(fn {waiting, _from, _kind} -> waiting != ref end, state.queue)
    {:noreply, grant(released(%{state | queue: queue}, ref))}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp manifest_of(path, manifests) do
    case File.stat(path, time: :posix) do
      {:ok, %File.Stat{size: size, mtime: mtime}} ->
        case Map.get(manifests, path) do
          {^size, ^mtime, manifest} ->
            {manifest, manifests}

          _ ->
            manifest = ApworldZip.manifest(path)
            {manifest, Map.put(manifests, path, {size, mtime, manifest})}
        end

      {:error, _reason} ->
        {nil, Map.delete(manifests, path)}
    end
  end

  # Who waits first gets their hold when it can be had: a release's hold beside the others of it (the first one also
  # bringing its custom_worlds/ up to date, alone meanwhile), the library alone once nobody holds a release
  defp grant(state) do
    with {:value, {ref, from, kind}} <- :queue.peek(state.queue),
         {:ok, answer, state} <- grantable(state, ref, kind) do
      GenServer.reply(from, {:ok, ref, answer})
      grant(%{state | queue: :queue.drop(state.queue)})
    else
      _ -> state
    end
  end

  defp grantable(%{exclusive: exclusive}, _ref, _kind) when exclusive != nil, do: :wait

  defp grantable(state, ref, {:shared, version} = kind) do
    if Map.get(state.running, version, 0) > 0 do
      {:ok, :ready, %{hold(state, ref, kind) | running: Map.update!(state.running, version, &(&1 + 1))}}
    else
      {:ok, :sync, %{hold(state, ref, {:syncing, version}) | exclusive: ref}}
    end
  end

  defp grantable(state, ref, :exclusive) do
    if Enum.all?(state.running, fn {_version, count} -> count == 0 end) do
      {:ok, :ready, %{hold(state, ref, :exclusive) | exclusive: ref}}
    else
      :wait
    end
  end

  defp hold(state, ref, kind), do: %{state | holders: Map.put(state.holders, ref, kind)}

  defp synced_hold(state, ref, true) do
    case Map.get(state.holders, ref) do
      {:syncing, version} ->
        running = Map.update(state.running, version, 1, &(&1 + 1))
        %{hold(state, ref, {:shared, version}) | running: running, exclusive: nil}

      _ ->
        state
    end
  end

  defp synced_hold(state, ref, false), do: released(state, ref)

  defp released(state, ref) do
    case Map.pop(state.holders, ref) do
      {nil, _holders} ->
        state

      {kind, holders} ->
        Process.demonitor(ref, [:flush])
        free(%{state | holders: holders}, kind, ref)
    end
  end

  defp free(state, {:shared, version}, _ref) do
    %{state | running: Map.update(state.running, version, 0, &max(&1 - 1, 0))}
  end

  defp free(%{exclusive: ref} = state, _kind, ref), do: %{state | exclusive: nil}
  defp free(state, _kind, _ref), do: state
end
