defmodule Randogeddon.Gateway.Minecraft do
  @moduledoc """
  The hosted Minecraft servers of the sessions' Minecraft Dig slots, run by the minecraft service
  (`archipelago/minecraft_host.py`) on the gateway's orders. A server starts when one of its slot's players joins
  (through the bridge's tunnel, `Randogeddon.Gateway.MinecraftTunnel`, `start/3`); it connects to Archipelago when its
  first player is on it (`/connect` in its console, with the slot's password, through the gateway like any client); it
  sleeps when no player has been on it for `idle_minutes` (the Administrators' setting); its world stays while it
  sleeps. While a player is on it, its session's game server doesn't sleep (`played`). A server's key is
  `<session>-p<number>` (lowercase), as the gateway makes it.

  A GenServer that owns an ETS table (the service's last answer by key, when each server last had a player, each
  seed's slots, why a start failed, when a session was last found not finished); the calls (`servers/2`, `start/3`,
  ...) run in the caller's process on that table. Every `look_every` ms (3 s) it looks at the service's servers (`GET
  /servers`) in a process of its own, the next look after the last one ended: a first player connects its server to
  Archipelago, a server whose session is finished (ended or paused: its game server is stopped) is stopped, one
  without players for `idle_minutes` sleeps; one asked to stop is asked again only after a minute. Nothing of it runs,
  and nothing is asked of the service, without its API and its token.

  **Seams** (the options): `api` (`MINECRAFT_API`, e.g. `http://minecraft:8002`; empty: no Minecraft is hosted),
  `token` (`MINECRAFT_TOKEN`, never the internal one; empty: nothing is asked of the service), `dirs` (the
  `Randogeddon.Gateway.SessionDirs`), `eula` (a function: Mojang's EULA accepted, `MINECRAFT_EULA`), `passwords` (a
  function of a session's ID: its slot passwords by slot name), `idle_minutes` (a function: how long it runs without a
  player; 0: always), `played` (told a session's ID while a player is on its server), `rules` (a function of a
  session's ID: its hosted slots and of them the ones hosted directly, `t:rules/0`; default none), `finished` (a
  function of a session's ID: it is finished; default never). For the tests: `look_every` (ms; `nil`: no looks in the
  background), `timeout` (ms, each request to the service), `name`.
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.MinecraftLogs
  alias Randogeddon.Core.Models.MinecraftServers
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.Minecraft.DigSlots
  alias Randogeddon.Gateway.Minecraft.FinishedSessions
  alias Randogeddon.Gateway.Minecraft.HostApi
  alias Randogeddon.Gateway.SessionDirs

  @no_token "The minecraft service has no token of its own (the operator's MINECRAFT_TOKEN)"
  @look_every 3_000
  # The service kills one that doesn't end by itself within 45 s
  @stop_again 60_000
  @host_starting "starting"
  @host_running "running"
  @host_crashed "crashed"

  @enforce_keys [:table, :api, :token, :dirs, :eula, :passwords, :idle_minutes, :rules, :played, :finished, :timeout]
  defstruct @enforce_keys

  @typedoc """
  A session's hosted slots and of them the ones hosted directly (only those get a server here): `SleepRules`'
  `hosted` and `direct`.
  """
  @type rules :: %{optional(:hosted) => Enumerable.t(), optional(:direct) => Enumerable.t(), optional(atom()) => term()}

  @typedoc "What the calls work with: the options and the table (`handle/1`)."
  @type t :: %__MODULE__{
          table: :ets.table(),
          api: String.t(),
          token: String.t(),
          dirs: SessionDirs.t(),
          eula: (-> boolean()),
          passwords: (String.t() -> %{optional(String.t()) => String.t()}),
          idle_minutes: (-> integer()),
          rules: (String.t() -> rules()),
          played: (String.t() -> term()),
          finished: (String.t() -> boolean()),
          timeout: timeout()
        }

  @type option ::
          {:api, String.t()}
          | {:token, String.t()}
          | {:dirs, SessionDirs.t()}
          | {:eula, (-> boolean())}
          | {:passwords, (String.t() -> %{optional(String.t()) => String.t()})}
          | {:idle_minutes, (-> integer())}
          | {:rules, (String.t() -> rules())}
          | {:played, (String.t() -> term())}
          | {:finished, (String.t() -> boolean())}
          | {:look_every, pos_integer() | nil}
          | {:timeout, timeout()}
          | {:name, GenServer.name()}

  @doc "Why no Minecraft server runs while the minecraft service's token isn't set."
  @spec no_minecraft_token() :: String.t()
  def no_minecraft_token, do: @no_token

  @doc "How often the minecraft service's servers are looked at (ms)."
  @spec look_every() :: pos_integer()
  def look_every, do: @look_every

  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    case Keyword.fetch(opts, :name) do
      {:ok, name} -> GenServer.start_link(__MODULE__, opts, name: name)
      :error -> GenServer.start_link(__MODULE__, opts)
    end
  end

  @doc "What the calls work with (the options and the table)."
  @spec handle(GenServer.server()) :: t()
  def handle(server), do: GenServer.call(server, :handle)

  @doc "Whether Minecraft is hosted here: the minecraft service's API and its token are set."
  @spec enabled?(GenServer.server() | t()) :: boolean()
  def enabled?(%__MODULE__{api: api, token: token}), do: String.trim(api) != "" and String.trim(token) != ""
  def enabled?(server), do: server |> handle() |> enabled?()

  # The minecraft service is there, but the gateway has no token for it: hosted Minecraft is off, and says why
  defp without_token?(%__MODULE__{api: api, token: token}), do: String.trim(api) != "" and String.trim(token) == ""

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    table = :ets.new(__MODULE__, [:set, :public, read_concurrency: true])

    minecraft = %__MODULE__{
      table: table,
      api: Keyword.get(opts, :api, ""),
      token: Keyword.get(opts, :token, ""),
      dirs: Keyword.fetch!(opts, :dirs),
      eula: Keyword.get(opts, :eula, fn -> false end),
      passwords: Keyword.get(opts, :passwords, fn _id -> %{} end),
      idle_minutes: Keyword.get(opts, :idle_minutes, fn -> 0 end),
      rules: Keyword.get(opts, :rules, fn _id -> %{} end),
      played: Keyword.get(opts, :played, fn _id -> true end),
      finished: Keyword.get(opts, :finished, fn _id -> false end),
      timeout: Keyword.get(opts, :timeout, HostApi.request_timeout())
    }

    if without_token?(minecraft) do
      Logger.warning(
        "No MINECRAFT_TOKEN (or it is INTERNAL_TOKEN): no Minecraft server is hosted. Set one, the same for the " <>
          "gateway and the minecraft service (openssl rand -hex 32)"
      )
    end

    look_every = Keyword.get(opts, :look_every, @look_every)
    _ = if enabled?(minecraft) and look_every != nil, do: send(self(), :look)
    {:ok, %{minecraft: minecraft, look_every: look_every, looking: nil}}
  end

  @impl GenServer
  @spec handle_call(:handle, GenServer.from(), map()) :: {:reply, t(), map()}
  def handle_call(:handle, _from, state), do: {:reply, state.minecraft, state}

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info(:look, %{looking: nil} = state) do
    minecraft = state.minecraft
    {_pid, ref} = spawn_monitor(fn -> look_logged(minecraft) end)
    {:noreply, %{state | looking: ref}}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, %{looking: ref} = state) do
    _ = Process.send_after(self(), :look, state.look_every)
    {:noreply, %{state | looking: nil}}
  end

  def handle_info(_message, state), do: {:noreply, state}

  defp look_logged(minecraft) do
    case look(minecraft) do
      :ok -> :ok
      {:error, why} -> Logger.debug("The minecraft service didn't answer: #{inspect(why)}")
    end
  rescue
    error -> Logger.debug("The minecraft service didn't answer: #{Exception.message(error)}")
  end

  @doc "Session `id`'s Minecraft Dig slots (each read once per seed file)."
  @spec slots_of(GenServer.server() | t(), String.t()) :: [DigSlots.slot()]
  def slots_of(%__MODULE__{} = minecraft, id) do
    case SessionDirs.seed(minecraft.dirs, id) do
      nil -> []
      seed -> slots_of_seed(minecraft, id, seed)
    end
  end

  def slots_of(server, id), do: server |> handle() |> slots_of(id)

  defp slots_of_seed(minecraft, id, seed) do
    modified = modified(seed)

    case :ets.lookup(minecraft.table, {:slots, seed}) do
      [{_key, ^modified, slots}] -> slots
      _other -> read_slots(minecraft, id, seed, modified)
    end
  end

  defp read_slots(minecraft, id, seed, modified) do
    found =
      case DigSlots.read(seed) do
        {:ok, slots} ->
          slots

        {:error, why} ->
          Logger.warning("#{id}'s seed: #{inspect(why)}")
          []
      end

    true = :ets.insert(minecraft.table, {{:slots, seed}, modified, found})
    found
  end

  defp modified(seed) do
    case File.lstat(seed, time: :posix) do
      {:ok, %File.Stat{mtime: mtime}} -> mtime
      {:error, _reason} -> nil
    end
  end

  defp key(id, slot), do: String.downcase("#{id}-p#{slot.number}")

  # Session `id`'s Minecraft Dig slot `slot`; `nil`: it has none of that name
  defp dig_slot(minecraft, id, slot), do: minecraft |> slots_of(id) |> Enum.find(&(&1.name == slot))

  defp known(minecraft, key) do
    case :ets.lookup(minecraft.table, {:known, key}) do
      [{_key, server}] -> server
      [] -> nil
    end
  end

  defp problem(minecraft, key) do
    case :ets.lookup(minecraft.table, {:problem, key}) do
      [{_key, problem}] -> problem
      [] -> nil
    end
  end

  defp member?(rules, kind, slot), do: rules |> Map.get(kind, []) |> Enum.member?(slot)

  defp request(minecraft, method, path, body \\ nil) do
    HostApi.request(minecraft.api, minecraft.token, method, path, body, minecraft.timeout)
  end

  defp success?({:ok, status, _body}), do: status in 200..299
  defp success?({:error, _reason}), do: false

  # Asks the minecraft service to stop server `key` (its world stays); `false`: it didn't, or doesn't answer
  defp stop_server(minecraft, key), do: success?(request(minecraft, "POST", "/servers/#{key}/stop", ""))

  @doc "Session `id`'s hosted Minecraft Dig slots and their servers (a slot played by an account runs its own)."
  @spec servers(GenServer.server() | t(), String.t()) :: MinecraftServers.t()
  def servers(%__MODULE__{} = minecraft, id) do
    rules = minecraft.rules.(id)

    views =
      for slot <- slots_of(minecraft, id), member?(rules, :hosted, slot.name) do
        view(minecraft, key(id, slot), slot.name, member?(rules, :direct, slot.name))
      end

    %MinecraftServers{servers: views, hosting: enabled?(minecraft) and minecraft.eula.() == true}
  end

  def servers(server, id), do: server |> handle() |> servers(id)

  defp view(minecraft, key, slot, direct) do
    host = known(minecraft, key)
    problem = problem_of(minecraft, key)
    since = if host, do: host.since
    players = if host, do: host.players, else: []
    MinecraftServers.view(slot, status(host), since: since, players: players, problem: problem, direct: direct)
  end

  # Why its last start failed (shown until it starts), else why none can
  defp problem_of(minecraft, key) do
    case problem(minecraft, key) do
      nil -> if without_token?(minecraft), do: @no_token
      problem -> problem
    end
  end

  defp status(%{status: @host_starting}), do: :starting
  defp status(%{status: @host_running}), do: :running
  defp status(%{status: @host_crashed}), do: :crashed
  defp status(_host), do: :asleep

  @doc """
  Where session `id`'s slot `slot`'s Minecraft server listens (host, port) while it runs (the host of the minecraft
  service's API, the port it says); `nil`: it doesn't.
  """
  @spec address(GenServer.server() | t(), String.t(), String.t()) :: {String.t(), integer()} | nil
  def address(%__MODULE__{} = minecraft, id, slot) do
    with %{} = dig_slot <- dig_slot(minecraft, id, slot),
         %{status: @host_running, port: port} <- known(minecraft, key(id, dig_slot)) do
      {api_host(minecraft.api), port}
    else
      _other -> nil
    end
  end

  def address(server, id, slot), do: server |> handle() |> address(id, slot)

  # The host: after `://`, before the first `:`
  defp api_host(api) do
    after_scheme =
      case String.split(api, "://", parts: 2) do
        [_scheme, rest] -> rest
        [all] -> all
      end

    after_scheme |> String.split(":", parts: 2) |> hd()
  end

  @doc """
  Starts session `id`'s slot `slot`'s server (its files for the seed first): `:ok` (also where it starts or runs
  already), or why it can't.
  """
  @spec start(GenServer.server() | t(), String.t(), String.t()) :: :ok | {:error, String.t()}
  def start(%__MODULE__{} = minecraft, id, slot) do
    with :ok <- hosted_here(minecraft),
         {:ok, dig_slot} <- dig_slot_named(minecraft, id, slot),
         :ok <- hosted_directly(minecraft, id, slot),
         :ok <- not_finished(minecraft, id) do
      start_server(minecraft, id, dig_slot, key(id, dig_slot))
    end
  end

  def start(server, id, slot), do: server |> handle() |> start(id, slot)

  defp hosted_here(minecraft) do
    cond do
      enabled?(minecraft) -> :ok
      without_token?(minecraft) -> {:error, @no_token}
      true -> {:error, "No Minecraft is hosted here"}
    end
  end

  defp dig_slot_named(minecraft, id, slot) do
    case dig_slot(minecraft, id, slot) do
      nil -> {:error, "#{slot} isn't a Minecraft Dig slot of this session"}
      dig_slot -> {:ok, dig_slot}
    end
  end

  defp hosted_directly(minecraft, id, slot) do
    if member?(minecraft.rules.(id), :direct, slot),
      do: :ok,
      else: {:error, "#{slot} isn't hosted directly (an Administrator's switch)"}
  end

  defp not_finished(minecraft, id) do
    if minecraft.finished.(id) == true, do: {:error, "its session is finished (reopen it first)"}, else: :ok
  end

  defp start_server(minecraft, id, dig_slot, key) do
    cond do
      match?(%{status: status} when status in [@host_starting, @host_running], known(minecraft, key)) ->
        :ok

      minecraft.eula.() != true ->
        refused(minecraft, key, "Mojang's EULA isn't accepted (the operator's MINECRAFT_EULA)")

      true ->
        with_seed(minecraft, id, dig_slot, key)
    end
  end

  defp with_seed(minecraft, id, dig_slot, key) do
    case SessionDirs.seed(minecraft.dirs, id) do
      nil -> {:error, "it has no seed"}
      seed -> ask_start(minecraft, id, dig_slot, key, Path.basename(seed))
    end
  end

  defp ask_start(minecraft, id, dig_slot, key, seed) do
    files = %{"session" => id, "slot" => dig_slot.name, "seed" => seed, "data" => dig_slot.data, "eula" => true}

    case put_and_start(minecraft, key, JSON.encode!(files)) do
      :ok ->
        true = :ets.delete(minecraft.table, {:problem, key})
        true = :ets.delete(minecraft.table, {:stopping, key})
        true = :ets.insert(minecraft.table, {{:last_player, key}, now()})
        Logger.info("Minecraft server of #{id}'s #{ConnectionLimits.printable(dig_slot.name)} starting")
        _ = look_logged(minecraft)
        :ok

      {:error, why} ->
        refused(minecraft, key, why)
    end
  end

  defp put_and_start(minecraft, key, files) do
    case request(minecraft, "PUT", "/servers/#{key}", files) do
      {:ok, status, _body} when status in 200..299 -> started(request(minecraft, "POST", "/servers/#{key}/start", ""))
      {:ok, status, _body} -> {:error, "The minecraft service answered #{HostApi.status_text(status)}"}
      {:error, _reason} -> {:error, "the minecraft service doesn't answer"}
    end
  end

  defp started({:ok, status, _body}) when status in 200..299, do: :ok

  defp started({:ok, status, body}) do
    {:error, HostApi.message(body) || "the minecraft service answered #{HostApi.status_text(status)}"}
  end

  defp started({:error, _reason}), do: {:error, "the minecraft service doesn't answer"}

  defp refused(minecraft, key, why) do
    true = :ets.insert(minecraft.table, {{:problem, key}, why})
    {:error, why}
  end

  @doc "Asks the minecraft service to stop session `id`'s slot `slot`'s server; `false`: it didn't, or there is none."
  @spec stop(GenServer.server() | t(), String.t(), String.t()) :: boolean()
  def stop(%__MODULE__{} = minecraft, id, slot) do
    case enabled?(minecraft) && dig_slot(minecraft, id, slot) do
      %{} = dig_slot -> stop_server(minecraft, key(id, dig_slot))
      _other -> false
    end
  end

  def stop(server, id, slot), do: server |> handle() |> stop(id, slot)

  @doc "Session `id`'s Minecraft Dig slots' server logs, their lines numbered above `since`, by slot."
  @spec log(GenServer.server() | t(), String.t(), integer()) :: MinecraftLogs.t()
  def log(%__MODULE__{} = minecraft, id, since) do
    logs = Map.new(slots_of(minecraft, id), fn slot -> {slot.name, slot_log(minecraft, key(id, slot), since)} end)
    %MinecraftLogs{logs: logs}
  end

  def log(server, id, since), do: server |> handle() |> log(id, since)

  # A log the service doesn't give (or that doesn't read) is empty
  defp slot_log(minecraft, key, since) do
    with true <- enabled?(minecraft),
         {:ok, status, body} when status in 200..299 <- request(minecraft, "GET", "/servers/#{key}/log?since=#{since}"),
         {:ok, lines} <- LogLines.from_json(body) do
      lines
    else
      _other -> %{lines: [], last: since}
    end
  end

  @doc """
  Session `id` is deleted: its servers and their worlds too, and what is kept of them here (for a new session of its
  ID). Only its own: not those of a session whose ID starts the same.
  """
  @spec remove(GenServer.server() | t(), String.t()) :: :ok
  def remove(%__MODULE__{} = minecraft, id) do
    table = minecraft.table
    dir = SessionDirs.dir(minecraft.dirs, id)
    seeds = :ets.select(table, [{{{:slots, :"$1"}, :_, :_}, [], [:"$1"]}])
    Enum.each(seeds, fn seed -> _ = String.starts_with?(seed, dir <> "/") and :ets.delete(table, {:slots, seed}) end)
    :ok = FinishedSessions.forget(table, id)
    kept = Enum.flat_map([:problem, :last_player, :stopping], &keys(table, &1))

    Enum.each(server_keys_of(id, kept), fn key ->
      true = :ets.delete(table, {:problem, key})
      true = :ets.delete(table, {:last_player, key})
      true = :ets.delete(table, {:stopping, key})
    end)

    _ = enabled?(minecraft) and delete_servers(minecraft, id)
    :ok
  end

  def remove(server, id), do: server |> handle() |> remove(id)

  defp delete_servers(minecraft, id) do
    Enum.each(server_keys_of(id, keys(minecraft.table, :known)), fn key ->
      _ = request(minecraft, "DELETE", "/servers/#{key}")
      true = :ets.delete(minecraft.table, {:known, key})
    end)
  end

  defp keys(table, kind), do: :ets.select(table, [{{{kind, :"$1"}, :_}, [], [:"$1"]}])

  @doc """
  Of the server `keys`, those of session `id` (`<id>-p<number>`, as the gateway makes them), and only those: not the
  ones of a session whose ID starts the same (`<id>-party-p2`, `<id>-p1-p1`).
  """
  @spec server_keys_of(String.t(), [String.t()]) :: [String.t()]
  def server_keys_of(id, keys) do
    own = Regex.compile!("\\A" <> Regex.escape(String.downcase(id)) <> "-p\\d+\\z")
    Enum.filter(keys, &Regex.match?(own, &1))
  end

  @doc """
  The session server `key` belongs to (`abc-p1-p2`: `abc-p1`), from the key the gateway made itself; never what the
  minecraft service's answer says (code in a hosted server could make it name any session). `nil`: no such key.
  """
  @spec session_of_key(String.t()) :: String.t() | nil
  def session_of_key(key) do
    case Regex.run(~r/\A(.+)-p\d+\z/, key) do
      [_all, session] when is_binary(session) -> session
      _other -> nil
    end
  end

  @doc """
  The minecraft service's servers now (`GET /servers`): a first player connects the server to Archipelago, one whose
  session is finished is stopped, an empty one sleeps. What the background does every `look_every` ms.
  """
  @spec look(GenServer.server() | t()) :: :ok | {:error, term()}
  def look(%__MODULE__{} = minecraft) do
    with {:ok, _status, body} <- request(minecraft, "GET", "/servers"),
         {:ok, servers} <- HostApi.servers(body) do
      now = now()
      idle = minecraft.idle_minutes.()
      Enum.each(servers, &look_at(minecraft, &1, now, idle))
    end
  end

  def look(server), do: server |> handle() |> look()

  defp look_at(minecraft, server, now, idle) do
    before = known(minecraft, server.key)
    true = :ets.insert(minecraft.table, {{:known, server.key}, server})
    _ = server.players != [] and first_player(minecraft, server, before, now)
    session = session_of_key(server.key)
    _ = server.players != [] and session != nil and minecraft.played.(session)
    _ = server.status in [@host_starting, @host_running] or :ets.delete(minecraft.table, {:stopping, server.key})

    if server.status in [@host_starting, @host_running] and session != nil and
         FinishedSessions.of(minecraft.table, session, minecraft.finished, FinishedSessions.again(), now) do
      # Its session ended or paused: its game server is stopped, so is it (its world stays; FinishedSessions late)
      stop_once(minecraft, server.key, "stops: its session is finished", now)
    else
      sleep_if_idle(minecraft, server, now, idle)
    end
  end

  # One that doesn't answer now is asked again at its next first player
  defp first_player(minecraft, server, before, now) do
    true = :ets.insert(minecraft.table, {{:last_player, server.key}, now})
    if before == nil or before.players == [], do: _ = connect(minecraft, server)
  end

  defp sleep_if_idle(minecraft, server, now, idle) do
    # The minecraft service's time where it has one: it goes on across the gateway's restarts. Its start isn't idle:
    # who started it is let in once it runs
    since = max(server.last_player || last_player(minecraft, server.key, now), server.since || 0)

    if server.status == @host_running and server.players == [] and idle > 0 and now - since >= idle * 60_000 do
      stop_once(minecraft, server.key, "sleeps: no player for #{idle} min", now)
    end
  end

  # One that takes its time to end is still running at the next looks: asked and told once
  defp stop_once(minecraft, key, why, now) do
    asked = :ets.lookup(minecraft.table, {:stopping, key})

    if asked == [] or now - elem(hd(asked), 1) >= @stop_again do
      Logger.info("Minecraft server #{key} #{why}")
      true = :ets.insert(minecraft.table, {{:stopping, key}, now})
      _ = stop_server(minecraft, key)
      :ok
    else
      :ok
    end
  end

  defp last_player(minecraft, key, now) do
    case :ets.lookup(minecraft.table, {:last_player, key}) do
      [{_key, at}] ->
        at

      [] ->
        true = :ets.insert(minecraft.table, {{:last_player, key}, now})
        now
    end
  end

  @doc "Session `id`'s slot `slot`'s server, if it runs, connects to Archipelago again (with a new password)."
  @spec reconnect(GenServer.server() | t(), String.t(), String.t()) :: :ok
  def reconnect(%__MODULE__{} = minecraft, id, slot) do
    _ =
      with %{} = dig_slot <- dig_slot(minecraft, id, slot),
           %{status: @host_running} = server <- known(minecraft, key(id, dig_slot)),
           {:error, why} <- connect(minecraft, server) do
        Logger.info("Minecraft server #{server.key} not reconnected: #{inspect(why)}")
      end

    :ok
  end

  def reconnect(server, id, slot), do: server |> handle() |> reconnect(id, slot)

  # Its first player is on it: it connects to Archipelago, through the relay that leads to its session's game server.
  # Only a slot hosted directly (one the gateway starts a server for) gets its password sent, whatever server the
  # minecraft service names
  defp connect(minecraft, server) do
    with id when id != nil <- session_of_key(server.key),
         %{} = slot <- Enum.find(slots_of(minecraft, id), &(key(id, &1) == server.key)) do
      if member?(minecraft.rules.(id), :direct, slot.name) do
        connect_slot(minecraft, server, id, slot.name)
      else
        Logger.info("Minecraft server #{ConnectionLimits.printable(server.key)} isn't hosted directly: not connected")
      end
    else
      _other -> :ok
    end
  end

  defp connect_slot(minecraft, server, id, slot) do
    case Map.fetch(minecraft.passwords.(id), slot) do
      {:ok, password} ->
        # The password in double quotes (the mod's argument); the passwords made here have no quotes or backslashes
        line = "connect 127.0.0.1 #{server.relay} \"#{password}\""
        body = JSON.encode!(%{"line" => line})
        sent(server.key, slot, request(minecraft, "POST", "/servers/#{server.key}/command", body))

      :error ->
        Logger.warning("No password for #{id}'s #{ConnectionLimits.printable(slot)}: not connected")
    end
  end

  defp sent(key, slot, {:ok, status, _body}) do
    as = ConnectionLimits.printable(slot)
    Logger.info("Minecraft server #{key} connects to Archipelago as #{as}: #{HostApi.status_text(status)}")
  end

  defp sent(_key, _slot, {:error, reason}), do: {:error, reason}

  defp now, do: System.system_time(:millisecond)
end
