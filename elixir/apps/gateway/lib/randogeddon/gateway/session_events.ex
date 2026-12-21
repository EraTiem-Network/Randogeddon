defmodule Randogeddon.Gateway.SessionEvents do
  @moduledoc """
  What happens on each running game server, heard by the gateway and written into the database (SessionEvents.kt;
  `Randogeddon.Core.Stores.SessionEvents.append/4`, through the option `append`): the tracker reads it from there, so
  nothing is lost while the tracker isn't connected (it restarts, or the player who wakes a sleeping session is in
  before it). The gateway is there whenever a game server runs: one connection each (a `Tracker` client, like the
  tracker's own, which MultiServer doesn't announce to the clients: `Randogeddon.Gateway.GameServer.own_url/1`), from
  the moment the server accepts clients (`started/5`) until it ends (`ended/2`); both are written too, so the tracker
  knows that nobody is connected any more. Players are let in once it listens (`await_listening/3`).

  Each listener is a process of its own (under this one's task supervisor): it writes the session's `start`, then
  connects as room.json's first slot with the room password of the start that runs (asked at each try: a crashed game
  server starts again with another) and writes what is kept of what it hears (`kept?/1`, `kept_form/1`). It tries
  again 1 s after it lost its connection, longer each time up to 5 s.

  Options (`start_link/1`): `append` (a session's ID, the time in ms, the kind and the packet's JSON text; default the
  database's), `clock` (ms, default the system's), `name` (`Randogeddon.Gateway.SessionEvents`; its task supervisor is
  named after it).
  """

  use GenServer

  require Logger

  alias Randogeddon.Core.Stores.SessionEvents, as: Store
  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.ProtocolJson
  alias Randogeddon.Gateway.RoomJson
  alias Randogeddon.Gateway.WsClient

  @link_tags ["DeathLink", "TrapLink"]
  @kept ~w(ItemSend ItemCheat Hint Goal Release Collect Join Part Chat ServerChat Countdown)
  @kept_text 1000
  @link_fields ["time", "source", "cause", "trap_name"]
  @listening_within 3_000
  # How long a listener waits for the next frame before it waits again (MultiServer pings well within it)
  @recv_timeout 60_000

  @type append :: (String.t(), integer(), Store.kind(), String.t() -> any())

  @type option :: {:append, append()} | {:clock, (-> integer())} | {:name, atom()}

  @doc "The links between games whose `Bounced` packets are kept (the feed shows them): the listener has these tags."
  @spec link_tags() :: [String.t()]
  def link_tags, do: @link_tags

  @doc """
  The most characters of one text a kept chat line or link event keeps: a real chat line, a death's cause or a trap's
  name is far shorter, but a client may send up to a frame's megabyte, which would be a row of that size for each.
  """
  @spec kept_text() :: pos_integer()
  def kept_text, do: @kept_text

  @doc "Whether `packet` of a game server is one to keep: a `PrintJSON` the tracker reads, or a link's `Bounced`."
  @spec kept?(ProtocolJson.value()) :: boolean()
  def kept?(packet) do
    case command(packet) do
      "PrintJSON" -> type(packet) in @kept
      "Bounced" -> packet |> ProtocolJson.get("tags") |> list() |> Enum.any?(&(&1 in @link_tags))
      _other -> false
    end
  end

  @doc """
  `packet` as it is kept (`kept?/1`): what a player writes at will is cut, a chat line's `message` and parts to
  `kept_text/0` characters each, a link's `Bounced` to its link tags and the fields the tracker reads (the rest of it
  is the sending client's own, of any size), their texts cut the same. Everything else MultiServer makes itself and is
  kept as it is.
  """
  @spec kept_form(ProtocolJson.object()) :: ProtocolJson.value()
  def kept_form(packet) do
    case {command(packet), type(packet)} do
      {"PrintJSON", type} when type in ["Chat", "ServerChat"] -> cut_chat(packet)
      {"Bounced", _type} -> cut_link(packet)
      _other -> packet
    end
  end

  defp command(packet), do: packet |> ProtocolJson.get("cmd") |> ProtocolJson.content()
  defp type(packet), do: packet |> ProtocolJson.get("type") |> ProtocolJson.content()

  defp list(value) when is_list(value), do: value
  defp list(_value), do: []

  defp cut(text) when is_binary(text) do
    if String.length(text) > @kept_text, do: String.slice(text, 0, @kept_text), else: text
  end

  defp cut(value), do: value

  defp cut_chat(packet) do
    packet = if ProtocolJson.get(packet, "message") == :missing, do: packet, else: cut_message(packet)

    case ProtocolJson.get(packet, "data") do
      parts when is_list(parts) -> ProtocolJson.put(packet, "data", Enum.map(parts, &cut_part/1))
      _none -> packet
    end
  end

  defp cut_message(packet), do: ProtocolJson.put(packet, "message", cut(ProtocolJson.get(packet, "message")))

  defp cut_part({:object, _pairs} = part) do
    case ProtocolJson.get(part, "text") do
      :missing -> part
      text -> ProtocolJson.put(part, "text", cut(text))
    end
  end

  defp cut_part(part), do: part

  defp cut_link(packet) do
    tags = packet |> ProtocolJson.get("tags") |> list() |> Enum.filter(&is_binary/1)
    kept_tags = Enum.filter(@link_tags, &(&1 in tags))

    case ProtocolJson.get(packet, "data") do
      {:object, _pairs} = data -> {:object, [{"cmd", "Bounced"}, {"tags", kept_tags}, {"data", link_data(data)}]}
      _none -> {:object, [{"cmd", "Bounced"}, {"tags", kept_tags}]}
    end
  end

  # The kept fields of a link's data, in the order of `@link_fields`
  defp link_data(data) do
    pairs =
      Enum.flat_map(@link_fields, fn field ->
        case link_field(ProtocolJson.get(data, field)) do
          :skip -> []
          value -> [{field, value}]
        end
      end)

    {:object, pairs}
  end

  # A string cut; a number (or true, false, null) as it came, if it is one of a sensible length; else not kept
  defp link_field(text) when is_binary(text), do: cut(text)
  defp link_field(nil), do: nil

  defp link_field(value) do
    case ProtocolJson.content(value) do
      nil -> :skip
      content -> if String.length(content) <= 32, do: value, else: :skip
    end
  end

  @doc "No listener yet."
  @spec start_link([option()]) :: GenServer.on_start()
  def start_link(opts) do
    name = Keyword.get(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, Keyword.put(opts, :name, name), name: name)
  end

  @doc """
  Session `id`'s game server accepts clients on `port` now: its `start` is written and its listener connects as the
  first slot of the room.json at `room`, with the room password `password` gives (asked at each try).
  """
  @spec started(GenServer.server(), String.t(), pos_integer(), Path.t(), (-> String.t() | nil)) :: :ok
  def started(server, id, port, room, password \\ fn -> nil end) do
    GenServer.call(server, {:started, id, port, room, password})
  end

  @doc "Session `id`'s game server ended: nobody is connected to it any more (its `stop` is written)."
  @spec ended(GenServer.server(), String.t()) :: :ok
  def ended(server, id), do: GenServer.call(server, {:ended, id})

  @doc "Waits for the `stop`s `ended/2` is still writing (the gateway stops: the database is closed after)."
  @spec flush(GenServer.server(), timeout()) :: :ok
  def flush(server, timeout \\ :infinity), do: GenServer.call(server, :flush, timeout)

  @doc """
  Nobody is connected to session `id`'s game server (the gateway started, none runs): its `stop`, which a killed
  gateway didn't write (its players would show as connected until the session's next start).
  """
  @spec stopped(GenServer.server(), String.t()) :: :ok
  def stopped(server, id), do: GenServer.call(server, {:stopped, id}, :infinity)

  @doc """
  `stopped/2` for each of `ids` (the session folders, at the gateway's start) whose session the database has, asked
  once (`known`: the IDs it has). A folder whose session is gone from it gets none (the events' foreign key would
  refuse it), said in one line. `known` failing (the database doesn't answer at the moment): each one's is tried, so
  a real session's isn't lost for it.
  """
  @spec stopped_all(GenServer.server(), [String.t()], (-> Enumerable.t())) :: :ok
  def stopped_all(server, ids, known) do
    gone =
      case known_ids(known) do
        nil -> []
        there -> Enum.reject(ids, &MapSet.member?(there, &1))
      end

    _ =
      if gone != [] do
        Logger.info("No stop for session folders the database has no session of: #{Enum.join(gone, ", ")}")
      end

    ids |> Enum.reject(&(&1 in gone)) |> Enum.each(&stopped(server, &1))
  end

  defp known_ids(known) do
    MapSet.new(known.())
  rescue
    error ->
      why = Exception.message(error)
      Logger.warning("Could not read which sessions there are, writing every folder's stop: #{why}")
      nil
  end

  @doc """
  Waits until the gateway listens to session `id`'s game server, `within` ms at most (it goes on without then: a
  player isn't kept out for it). At once where no listener runs.
  """
  @spec await_listening(GenServer.server(), String.t(), non_neg_integer()) :: :ok
  def await_listening(server, id, within \\ @listening_within) do
    GenServer.call(server, {:await, id, within}, within + 5_000)
  end

  # The process: its listeners by session (`%{pid, listening, waiters}`), the `stop`s being written (by monitor), the
  # callers of `flush/2`

  @impl GenServer
  @spec init([option()]) :: {:ok, map()}
  def init(opts) do
    name = Keyword.fetch!(opts, :name)
    {:ok, tasks} = Task.Supervisor.start_link()

    state = %{
      name: name,
      tasks: tasks,
      append: Keyword.get(opts, :append, &Store.append/4),
      clock: Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end),
      listeners: %{},
      stops: MapSet.new(),
      flushing: []
    }

    {:ok, state}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()} | {:noreply, map()}
  def handle_call({:started, id, port, room, password}, _from, state) do
    state = drop_listener(state, id)
    events = self()
    writer = writer(state)

    {:ok, pid} =
      Task.Supervisor.start_child(state.tasks, fn -> listener(events, writer, id, port, room, password) end)

    {:reply, :ok, put_in(state.listeners[id], %{pid: pid, listening: false, waiters: []})}
  end

  def handle_call({:ended, id}, _from, state) do
    if Map.has_key?(state.listeners, id) do
      state = drop_listener(state, id)
      writer = writer(state)
      %Task{ref: ref} = Task.Supervisor.async_nolink(state.tasks, fn -> writer.(id, :stop, "") end)
      {:reply, :ok, %{state | stops: MapSet.put(state.stops, ref)}}
    else
      {:reply, :ok, state}
    end
  end

  def handle_call(:flush, from, state) do
    if MapSet.size(state.stops) == 0,
      do: {:reply, :ok, state},
      else: {:noreply, %{state | flushing: [from | state.flushing]}}
  end

  def handle_call({:stopped, id}, _from, state) do
    _ = writer(state).(id, :stop, "")
    {:reply, :ok, state}
  end

  def handle_call({:await, id, within}, from, state) do
    case state.listeners[id] do
      %{listening: false} = listener ->
        _timer = Process.send_after(self(), {:waited, id, from}, within)
        {:noreply, put_in(state.listeners[id], %{listener | waiters: [from | listener.waiters]})}

      _listening_or_none ->
        {:reply, :ok, state}
    end
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({:listening, id, pid}, state) do
    case state.listeners[id] do
      %{pid: ^pid} = listener ->
        Enum.each(listener.waiters, &GenServer.reply(&1, :ok))
        {:noreply, put_in(state.listeners[id], %{listener | listening: true, waiters: []})}

      _other ->
        {:noreply, state}
    end
  end

  def handle_info({:waited, id, from}, state) do
    case state.listeners[id] do
      %{waiters: waiters} = listener ->
        _ = if from in waiters, do: GenServer.reply(from, :ok)
        {:noreply, put_in(state.listeners[id], %{listener | waiters: List.delete(waiters, from)})}

      nil ->
        {:noreply, state}
    end
  end

  def handle_info({ref, _written}, state) when is_reference(ref) do
    _ = Process.demonitor(ref, [:flush])
    {:noreply, stop_written(state, ref)}
  end

  def handle_info({:DOWN, ref, :process, _pid, _reason}, state), do: {:noreply, stop_written(state, ref)}
  def handle_info(_message, state), do: {:noreply, state}

  defp stop_written(state, ref) do
    stops = MapSet.delete(state.stops, ref)

    if MapSet.size(stops) == 0 do
      Enum.each(state.flushing, &GenServer.reply(&1, :ok))
      %{state | stops: stops, flushing: []}
    else
      %{state | stops: stops}
    end
  end

  # Its listener ended (a waiter goes on without it)
  defp drop_listener(state, id) do
    case Map.pop(state.listeners, id) do
      {nil, _listeners} ->
        state

      {listener, listeners} ->
        _ = Task.Supervisor.terminate_child(state.tasks, listener.pid)
        Enum.each(listener.waiters, &GenServer.reply(&1, :ok))
        %{state | listeners: listeners}
    end
  end

  # Writes an event; what fails is logged, never raised
  defp writer(%{append: append, clock: clock}) do
    fn id, kind, packet ->
      try do
        _ = append.(id, clock.(), kind, packet)
        :ok
      rescue
        error -> Logger.warning("Could not write #{id}'s event (#{kind}): #{Exception.message(error)}")
      end
    end
  end

  # A listener

  defp listener(events, writer, id, port, room, password) do
    _ = writer.(id, :start, "")
    listen_on(events, writer, id, GameServer.own_url(port), room, password, 1)
  end

  defp listen_on(events, writer, id, url, room, password, pause) do
    result =
      case RoomJson.first_slot(RoomJson.new(room)) do
        {nil, _room} -> {:error, "no slot in #{Path.basename(room)}"}
        {slot, _room} -> listen(events, writer, id, url, slot, password_of(password))
      end

    pause =
      case result do
        {:lost, why} -> tried_again(id, why, 1)
        {:error, why} -> tried_again(id, why, pause)
      end

    Process.sleep(pause * 1_000)
    listen_on(events, writer, id, url, room, password, min(pause * 2, 5))
  end

  # Logged; the pause before the next try (from 1 s again where it had been connected)
  defp tried_again(id, why, pause) do
    Logger.info("Listening to #{id}: #{if is_binary(why), do: why, else: inspect(why)}")
    pause
  end

  defp password_of(password) do
    password.() || ""
  catch
    :exit, _reason -> ""
  end

  defp listen(events, writer, id, url, slot, password) do
    case WsClient.connect(url) do
      {:ok, client, frames} ->
        listener = %{events: events, writer: writer, id: id, slot: slot, password: password, connected: false}
        {result, client} = room_info(client, frames, listener)
        :ok = WsClient.close(client)
        result

      {:error, reason} ->
        {:error, reason}
    end
  end

  # The packets up to MultiServer's RoomInfo, then the Connect
  defp room_info(client, frames, listener) do
    case next_packets(client, frames) do
      {:ok, packets, rest, client} -> after_packets(client, packets, rest, listener)
      {:error, reason, client} -> {{:error, reason}, client}
    end
  end

  defp after_packets(client, packets, rest, listener) do
    case Enum.drop_while(packets, &(command(&1) != "RoomInfo")) do
      [] -> room_info(client, rest, listener)
      [room_info | after_room_info] -> connect(client, room_info, after_room_info, rest, listener)
    end
  end

  defp connect(client, room_info, packets, rest, listener) do
    version =
      case ProtocolJson.get(room_info, "version") do
        :missing -> {:object, [{"major", 0}, {"minor", 6}, {"build", 0}, {"class", "Version"}]}
        version -> version
      end

    connect =
      {:object,
       [
         {"cmd", "Connect"},
         {"password", listener.password},
         {"game", ""},
         {"name", listener.slot},
         {"uuid", "randogeddon-events"},
         {"version", version},
         {"items_handling", 0},
         {"tags", ["Tracker" | @link_tags]},
         {"slot_data", false}
       ]}

    case WsClient.send_text(client, ProtocolJson.encode([connect])) do
      {:ok, client} -> heard(client, packets, rest, listener)
      {:error, client, reason} -> {{:error, reason}, client}
    end
  end

  # Each packet heard, then the next frame's
  defp heard(client, [], rest, listener) do
    case next_packets(client, rest) do
      {:ok, packets, rest, client} -> heard(client, packets, rest, listener)
      {:error, reason, client} -> {failure(listener, reason), client}
    end
  end

  defp heard(client, [packet | packets], rest, listener) do
    case command(packet) do
      "Connected" ->
        _ = listener.connected or Logger.info("Listening to #{listener.id} as #{printable(listener.slot)}")
        send(listener.events, {:listening, listener.id, self()})
        heard(client, packets, rest, %{listener | connected: true})

      "ConnectionRefused" ->
        errors = present(ProtocolJson.get(packet, "errors"))
        {failure(listener, "refused (#{ProtocolJson.encode(errors)})"), client}

      _other ->
        _ = kept?(packet) and listener.writer.(listener.id, :packet, packet |> kept_form() |> ProtocolJson.encode())
        heard(client, packets, rest, listener)
    end
  end

  # A connection that had been let in was lost; else it failed
  defp failure(%{connected: true}, reason), do: {:lost, reason}
  defp failure(_listener, reason), do: {:error, reason}

  defp printable(text), do: ConnectionLimits.printable(text)

  defp present(:missing), do: nil
  defp present(value), do: value

  # The packets of the next text frame (from `frames`, else read), and the frames after it
  defp next_packets(client, [{:text, text} | rest]) do
    case ProtocolJson.decode(text) do
      {:ok, packets} when is_list(packets) -> {:ok, Enum.filter(packets, &ProtocolJson.object?/1), rest, client}
      _not_packets -> {:error, :not_packets, client}
    end
  end

  defp next_packets(client, [{:ping, data} | rest]) do
    case WsClient.pong(client, data) do
      {:ok, client} -> next_packets(client, rest)
      {:error, client, reason} -> {:error, reason, client}
    end
  end

  defp next_packets(client, [{:close, _code, _reason} | _rest]), do: {:error, :closed, client}
  defp next_packets(client, [_frame | rest]), do: next_packets(client, rest)

  defp next_packets(client, []) do
    case WsClient.recv(client, @recv_timeout) do
      {:ok, client, frames} -> next_packets(client, frames)
      {:error, client, :timeout, []} -> next_packets(client, [])
      {:error, client, reason, _frames} -> {:error, reason, client}
    end
  end
end
