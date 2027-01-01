defmodule Randogeddon.Gateway.UploadedSeeds do
  @moduledoc """
  Seeds generated elsewhere (the Launcher's `AP_<seed>.zip`), uploaded to become a session's: checked and written anew
  (`Randogeddon.Gateway.UploadedZip`), their multidata read with the release's own restricted loader (`seed_info.py`, as
  Archipelago's user, bounded in time and memory), then kept under a token until the tracker makes the session
  (`install/3`) or an hour has passed. At most 8 wait at once.

  This process keeps the tokens; the work of an upload (unpacking, seed_info.py) is done in the caller's process, after
  it reserved one of the 8 places (given back when it ends, also by a crash). What a gateway before this one left in
  `seed-uploads/` goes at the start: nobody has its tokens any more.

  `Randogeddon.Gateway.Running` starts it.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.SeedInfo
  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.Confine
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.KeptFiles
  alias Randogeddon.Gateway.LogSecrets
  alias Randogeddon.Gateway.ProcessRun
  alias Randogeddon.Gateway.ProcessTemp
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SeedFiles
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SharedFolder
  alias Randogeddon.Gateway.UploadedZip

  # How long an uploaded seed waits for its session before it is deleted, and how many wait at once
  @kept 60 * 60_000
  @max_waiting 8
  # How long seed_info.py may take to read an uploaded seed, and how many of its last lines are kept (for its error)
  @seed_info_time 120_000
  @seed_info_lines 20
  # The address space seed_info.py may take: an uploaded multidata unpickles to many times its size
  @seed_info_memory 3 * 1024 * 1024 * 1024
  # The games of the lock slots: their locks are set up when a seed is generated here, so not for one from elsewhere
  @lock_games ["World Locks", "Lockageddon"]

  defp seed_name, do: ~r/\A[0-9A-Za-z_-]{1,64}\z/

  @typedoc """
  `start_link/1`'s options: `ap_root`, `data_dir` (required), `dirs` (the sessions' files; by default `data_dir`'s),
  `python` (`python`), `user` (Archipelago's; default the application's `:process_user`), `temp_parent`
  (`ProcessTemp`'s), `clock` (ms, for the tests), `seed_info_time` (ms), `name`.
  """
  @type option ::
          {:ap_root, Path.t()}
          | {:data_dir, Path.t()}
          | {:dirs, SessionDirs.t()}
          | {:python, String.t()}
          | {:user, ProcessUser.t() | nil}
          | {:temp_parent, Path.t()}
          | {:clock, (-> integer())}
          | {:seed_info_time, pos_integer()}
          | {:name, GenServer.name()}

  @doc "The process keeping the uploaded seeds."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "Checks `upload` and keeps it for its session; why not (as the form shows it) for one that isn't taken."
  @spec take(GenServer.server(), SeedUpload.t()) :: {:ok, SeedInfo.t()} | {:error, String.t()}
  def take(server, %SeedUpload{} = upload) do
    case GenServer.call(server, :reserve) do
      {:ok, config, reservation} ->
        try do
          case checked(config, upload) do
            {:ok, info, file} -> GenServer.call(server, {:keep, reservation, info, file})
            {:error, _} = error -> error
          end
        after
          GenServer.cast(server, {:release, reservation})
        end

      {:error, _} = error ->
        error
    end
  end

  @doc """
  The seed kept under `token` becomes session `id`'s; `nil`: no such one (any more); a conflict if the session has a
  seed already.
  """
  @spec install(GenServer.server(), String.t(), String.t()) ::
          {:ok, SeedInfo.t()} | nil | {:error, {:conflict, String.t()}}
  def install(server, id, token) do
    case GenServer.call(server, {:install, id, token}, 60_000) do
      {:ok, info, dirs} ->
        :ok = KeptFiles.keep(dirs, id)
        {:ok, info}

      none ->
        none
    end
  end

  @doc "The seed kept under `token` won't become a session: deleted; `false`: no such one."
  @spec drop(GenServer.server(), String.t()) :: boolean()
  def drop(server, token), do: GenServer.call(server, {:drop, token})

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    data_dir = Keyword.fetch!(opts, :data_dir)
    folder = Path.join(data_dir, "seed-uploads")
    # What a gateway before this one left: nobody has its tokens any more
    _ = folder |> File.ls() |> elem_or([]) |> Enum.each(&File.rm(Path.join(folder, &1)))

    config = %{
      ap_root: Keyword.fetch!(opts, :ap_root),
      python: Keyword.get(opts, :python, "python"),
      user: Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end),
      temp_parent: Keyword.get_lazy(opts, :temp_parent, &ProcessTemp.default_parent/0),
      seed_info_time: Keyword.get(opts, :seed_info_time, @seed_info_time),
      folder: folder
    }

    clock = Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end)

    {:ok,
     %{
       config: config,
       dirs: Keyword.get(opts, :dirs) || SessionDirs.new(data_dir),
       clock: clock,
       waiting: %{},
       reserved: %{}
     }}
  end

  defp elem_or({:ok, value}, _default), do: value
  defp elem_or(_error, default), do: default

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call(:reserve, {caller, _tag}, state) do
    state = forget_old(state)

    if map_size(state.waiting) + map_size(state.reserved) >= @max_waiting do
      {:reply, {:error, "too many uploaded seeds wait for their session; try again later"}, state}
    else
      reservation = Process.monitor(caller)
      {:reply, {:ok, state.config, reservation}, %{state | reserved: Map.put(state.reserved, reservation, true)}}
    end
  end

  def handle_call({:keep, reservation, info, file}, _from, state) do
    state = release(state, reservation)
    waiting = Map.put(state.waiting, info.token, %{file: file, info: info, since: state.clock.()})

    Logger.info(
      "Seed #{info.seed_name} uploaded (#{length(info.slots)} slots, generated with " <>
        "#{ConnectionLimits.printable(info.generated_with)}): waits for its session"
    )

    {:reply, {:ok, info}, %{state | waiting: waiting}}
  end

  def handle_call({:install, id, token}, _from, state) do
    state = forget_old(state)

    case Map.get(state.waiting, token) do
      nil ->
        {:reply, nil, state}

      seed ->
        if SessionDirs.seed(state.dirs, id) != nil do
          {:reply, {:error, {:conflict, "Session #{id} has a seed already"}}, state}
        else
          {:reply, move(state.dirs, id, seed), %{state | waiting: Map.delete(state.waiting, token)}}
        end
    end
  end

  def handle_call({:drop, token}, _from, state) do
    case Map.pop(state.waiting, token) do
      {nil, _waiting} ->
        {:reply, false, state}

      {seed, waiting} ->
        _ = File.rm(seed.file)
        {:reply, true, %{state | waiting: waiting}}
    end
  end

  @impl GenServer
  @spec handle_cast(term(), map()) :: {:noreply, map()}
  def handle_cast({:release, reservation}, state), do: {:noreply, release(state, reservation)}

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:DOWN, reservation, :process, _pid, _reason}, state) do
    {:noreply, %{state | reserved: Map.delete(state.reserved, reservation)}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp release(state, reservation) do
    Process.demonitor(reservation, [:flush])
    %{state | reserved: Map.delete(state.reserved, reservation)}
  end

  defp move(dirs, id, seed) do
    dir = SessionDirs.dir(dirs, id)
    File.mkdir_p!(dir)
    target = Path.join(dir, "AP_#{seed.info.seed_name}.zip")

    case File.rename(seed.file, target) do
      :ok ->
        Logger.info("Uploaded seed #{seed.info.seed_name} is session #{id}'s")
        {:ok, seed.info, dirs}

      {:error, reason} ->
        _ = File.rm(seed.file)
        raise "The uploaded seed can't become session #{id}'s: #{inspect(reason)}"
    end
  end

  defp forget_old(state) do
    now = state.clock.()
    {old, waiting} = Map.split_with(state.waiting, fn {_token, seed} -> now - seed.since > @kept end)
    Enum.each(old, fn {_token, seed} -> File.rm(seed.file) end)
    %{state | waiting: waiting}
  end

  # The upload's work, in the caller's process: its release, its bytes, its zip written anew, its multidata read
  defp checked(config, upload) do
    release = upload.ap_version || newest(config.ap_root)

    with {:ok, home} <- release_home(config.ap_root, release),
         {:ok, bytes} <- base64(upload.base64) do
      token = Base.encode16(:crypto.strong_rand_bytes(16), case: :lower)
      File.mkdir_p!(config.folder)
      :ok = readable(config.user, config.folder)
      file = Path.join(config.folder, token <> ".zip")

      case taken(config, home, bytes, file) do
        {:ok, entries, read} ->
          {:ok, info(token, release, entries, read), file}

        {:error, _} = error ->
          _ = File.rm(file)
          error
      end
    end
  end

  defp newest(ap_root) do
    case Archipelago.newest(ap_root) do
      {:ok, newest} -> newest
      :error -> ""
    end
  end

  # Only an installed release: its name becomes a path
  defp release_home(ap_root, release) do
    if release in Archipelago.versions(ap_root) do
      case Archipelago.home(ap_root, release) do
        {:ok, home} -> {:ok, home}
        {:error, _} -> {:error, "Archipelago #{release} isn't here"}
      end
    else
      {:error, "Archipelago #{ConnectionLimits.printable(release)} isn't here"}
    end
  end

  defp base64(text) do
    case Base.decode64(text, padding: false) do
      {:ok, bytes} -> {:ok, bytes}
      :error -> {:error, "it isn't base64"}
    end
  end

  defp taken(config, home, bytes, file) do
    with {:ok, entries} <- UploadedZip.clean(bytes, file),
         :ok <- readable(config.user, file),
         {:ok, read} <- read(config, home, file),
         :ok <- seed_checks(read) do
      {:ok, entries, read}
    end
  rescue
    error ->
      _ = File.rm(file)
      reraise error, __STACKTRACE__
  end

  defp readable(nil, _path), do: :ok

  defp readable(user, path) do
    _ = ProcessUser.readable(user, path)
    :ok
  end

  defp seed_checks(read) do
    lock = Enum.find(read.slots, &(&1.game in @lock_games))

    cond do
      read.problem != nil ->
        {:error, read.problem}

      not Regex.match?(seed_name(), read.seed_name) ->
        {:error, "its seed has no name Archipelago gives one"}

      read.slots == [] ->
        {:error, "it has no slot for a player"}

      lock != nil ->
        name = ConnectionLimits.printable(lock.name)
        {:error, "it has a #{lock.game} slot (#{name}): locks only work for a seed generated here"}

      true ->
        :ok
    end
  end

  defp info(token, release, entries, read) do
    %SeedInfo{
      token: token,
      seed_name: read.seed_name,
      release: release,
      generated_with: read.version,
      slots: Enum.map(read.slots, &%{name: &1.name, game: &1.game}),
      spoiler: entries.spoiler != nil,
      files: entries.files
    }
  end

  # seed_info.py's answer about the seed (its JSON file), as Archipelago's user, bounded in time and memory
  defp read(config, home, zip) do
    {:ok, work} = ProcessTemp.make("seed-info", parent: config.temp_parent, user: config.user)

    try do
      answer = Path.join(work, "seed-info.json")
      command = [Archipelago.python(home, config.python), "seed_info.py", Path.expand(zip), answer]
      start = [user: config.user, memory: @seed_info_memory, confine: Confine.script(work, [zip])]
      options = [start: start, limit: config.seed_info_time]

      case ProcessRun.run(command, home, {:queue.new(), 0}, &keep/2, options) do
        {:ok, %{ended: :stopped}} -> {:error, "reading it took too long"}
        {:ok, %{status: 0}} -> answer(work)
        {:ok, %{acc: {lines, _count}}} -> unreadable(:queue.to_list(lines))
        {:error, reason} -> raise "seed_info.py could not be started: #{inspect(reason)}"
      end
    after
      ProcessTemp.remove(work)
    end
  end

  # Only its end is of use (the error): its last lines
  defp keep(line, {lines, count}) when count >= @seed_info_lines, do: {:queue.in(line, :queue.drop(lines)), count}
  defp keep(line, {lines, count}), do: {:queue.in(line, lines), count + 1}

  defp unreadable(lines) do
    output = lines |> Enum.join("\n") |> String.trim() |> String.split("\n")
    Logger.info("seed_info.py: #{output |> Enum.take(-3) |> Enum.map_join(" | ", &LogSecrets.one_line/1)}")
    {:error, "it can't be read as a seed (#{ConnectionLimits.printable(List.last(output))})"}
  end

  # Written by Archipelago's user: only a regular file is read, never through a link
  defp answer(work) do
    with {:ok, text} <- SharedFolder.read_text(work, "seed-info.json", SeedFiles.max_answer_file()),
         {:ok, read} <- seed_read(text) do
      {:ok, read}
    else
      {:error, reason} -> raise "seed_info.py's answer can't be read: #{inspect(reason)}"
    end
  end

  # seed_info.py's answer
  defp seed_read(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, problem} <- ApiJson.optional_string(object, "problem"),
         {:ok, seed_name} <- ApiJson.string(object, "seed_name", ""),
         {:ok, version} <- ApiJson.string(object, "version", ""),
         {:ok, slots} <- ApiJson.list(object, "slots", [], &slot/1) do
      {:ok, %{problem: problem, seed_name: seed_name, version: version, slots: slots}}
    end
  end

  defp slot(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, game} <- ApiJson.string(object, "game", :required) do
      {:ok, %{slot: slot, name: name, game: game}}
    end
  end
end
