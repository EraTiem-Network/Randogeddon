defmodule Randogeddon.Tracker.Live.TrackerService do
  @moduledoc """
  Follows a session's room through the Archipelago network protocol and feeds its state
  (`Randogeddon.Tracker.State.SessionState`), one process per session; started under
  `Randogeddon.Tracker.Live.Trackers`.

  One *primary* connection (`Randogeddon.Tracker.Live.Connection`, tag `Tracker`) gets the room-wide information:
  `RoomInfo`, the data package and the data storage keys of the hints and client status of all slots (and the lock
  slots' data). What is said to everyone (every `PrintJSON`: the feed, who joins and leaves) it doesn't take from
  there where the session's events are kept (`events`): the gateway hears that from the game server's start and keeps
  it in the database, and the tracker reads it in order, about once a second. It then starts one *secondary*
  connection per other slot (tags `Tracker`, `NoText`), only to learn that slot's checked locations and received
  items, which the server sends to the slot's own connections only. A connection that ends is started again after
  1, 2, 4, then 5 s; the secondaries end with the primary.

  Its history is those events: at its start the slots are set up from `room` and every event of the session is
  replayed onto the baseline (the state kept with its last snapshot, `snapshots`),
  so nothing is lost while the tracker isn't running. A cheat's feed line and a key location handed out are written
  there too.

  The feed's lines go to the database once their names are known (`lines`), so the feed can go back to the session's
  start. A session that has none there yet gets those of before from its events first (`History`), in a process of its
  own.

  Its options: `session_id`, `room` (a function: its `Randogeddon.Tracker.State.Room`, `nil`: none yet),
  `events` (a module like `Randogeddon.Core.Stores.SessionEvents`: `append/4`, `read_after/2`; `nil`: heard here only,
  nothing kept), `snapshots` (like `Randogeddon.Core.Stores.SessionSnapshots`: `baseline/1`),
  `lines` (like `Randogeddon.Core.Stores.FeedLines`: `last/1`, `add/2`; `nil`: not written),
  `server_url` (a function: where its MultiServer runs, `nil` while it doesn't; `server_url/2` makes it),
  `room_password` (a function: the room password of its current start), `on_key` (a function called at once when a lock
  slot received something; it must not call this tracker), `clock` (epoch ms), `name`, and for the tests
  `second_ms` (the length of the waits' second) and `timeout` (a connection's handshake).

  All access to the state goes through `read/2`, `update/2` and `get_and_update/2`, one at a time: the connections and
  the web layer never see it half-updated. A function given there that raises raises in its caller.
  """

  use GenServer, restart: :transient

  require Logger

  alias Randogeddon.Tracker.Live.Connection
  alias Randogeddon.Tracker.Sessions.Ranges
  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.History
  alias Randogeddon.Tracker.State.Kept
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Lines.CheatLine
  alias Randogeddon.Tracker.State.Lines.CheckedLocation
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Names
  alias Randogeddon.Tracker.State.Output
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.ViewJson

  # Where the tracker's connections reach MultiServer itself (not the gateway's relay): MultiServer tells the clients
  # nothing of their joining or leaving there (the gateway's `GameServer` has the same path)
  @own_connection_path "/randogeddon-own"
  @max_backoff 5
  @no_server_retry 5
  # What only the primary connection takes: the room-wide information
  @room_packets ["SetReply", "Retrieved", "DataPackage", "RoomInfo"]

  defstruct [
    :session_id,
    :room,
    :events,
    :snapshots,
    :lines,
    :server_url,
    :room_password,
    :on_key,
    :state,
    second_ms: 1_000,
    timeout: 30_000,
    lines_from: nil,
    last_error: nil,
    last_error_refused: false,
    connected_once: false,
    primary: nil,
    primary_slot: nil,
    url: nil,
    connections: %{},
    backoff: 1,
    slot_backoff: %{}
  ]

  @typedoc "A connection's part: the primary, or the secondary of a slot (its number and name)."
  @type role :: :primary | {:secondary, integer(), String.t()}

  @type t :: %__MODULE__{
          session_id: String.t(),
          room: (-> Room.t() | nil),
          events: module() | nil,
          snapshots: module() | nil,
          lines: module() | nil,
          lines_from: nil | pid() | :start,
          server_url: (-> String.t() | nil),
          room_password: (-> String.t() | nil),
          on_key: (-> any()),
          state: SessionState.t(),
          second_ms: pos_integer(),
          timeout: timeout(),
          last_error: String.t() | nil,
          last_error_refused: boolean(),
          connected_once: boolean(),
          primary: pid() | nil,
          primary_slot: integer() | nil,
          url: String.t() | nil,
          connections: %{optional(pid()) => role()},
          backoff: pos_integer(),
          slot_backoff: %{optional(integer()) => pos_integer()}
        }

  @typedoc "Why it isn't connected (`nil` while it is), whether the server turned it away, whether it ever was."
  @type status :: %{last_error: String.t() | nil, last_error_refused: boolean(), connected_once: boolean()}

  @doc "Where a tracker's connections reach the game server running on `port` of the gateway's `host`."
  @spec server_url(String.t(), :inet.port_number()) :: String.t()
  def server_url(host, port), do: "ws://#{host}:#{port}#{@own_connection_path}"

  @doc "Starts the tracker of a session (see the options above)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(opts) do
    {name, opts} = Keyword.pop(opts, :name)
    # While nothing happens in the session it gives back the memory its last packets took
    GenServer.start_link(__MODULE__, opts, [hibernate_after: 5_000] ++ if(name, do: [name: name], else: []))
  end

  @doc "What `fun` makes of the state."
  @spec read(GenServer.server(), (SessionState.t() -> result)) :: result when result: term()
  def read(server, fun), do: server |> GenServer.call({:get_and_update, &{fun.(&1), &1}}) |> result()

  @doc "The state changed by `fun` (`Randogeddon.Tracker.State.Logic.on_available/5`, ...)."
  @spec update(GenServer.server(), (SessionState.t() -> SessionState.t())) :: :ok
  def update(server, fun), do: server |> GenServer.call({:get_and_update, &{:ok, fun.(&1)}}) |> result()

  @doc "`fun`'s result, with the state it makes (`Randogeddon.Tracker.State.Logic.choose_available_by/3`)."
  @spec get_and_update(GenServer.server(), (SessionState.t() -> {result, SessionState.t()})) :: result
        when result: term()
  def get_and_update(server, fun), do: server |> GenServer.call({:get_and_update, fun}) |> result()

  defp result({:ok, value}), do: value
  defp result({:raised, exception, stacktrace}), do: reraise(exception, stacktrace)

  @doc "Why it isn't connected, for the dashboard."
  @spec status(GenServer.server()) :: status()
  def status(server), do: GenServer.call(server, :status)

  @doc """
  The game server was told to check the key location `location` (`/send_location`): kept among the session's events,
  so after a restart it isn't sent again, and marked at once. Without the events, or if keeping fails, only in the
  state.
  """
  @spec handed_out(GenServer.server(), integer()) :: :ok
  def handed_out(server, location), do: GenServer.call(server, {:handed_out, location})

  @doc """
  A cheat for the live feed (`CheatLine`): kept among the session's events (and taken from there, as every event);
  without them, or if that fails, straight into the feed. An item hint of only the slot is a hint at once.
  """
  @spec cheat(GenServer.server(), CheatLine.t()) :: :ok
  def cheat(server, %CheatLine{} = line), do: GenServer.call(server, {:cheat, line})

  @doc """
  The locations a location cheat (`action`) is about to check, before its commands go to the game server: a line
  without a feed line, kept among the session's events so it comes before the cheat's sends. Nothing for none.
  """
  @spec cheat_checks(GenServer.server(), atom(), [CheckedLocation.t()]) :: :ok
  def cheat_checks(_server, _action, []), do: :ok

  def cheat_checks(server, action, checks) do
    GenServer.call(server, {:cheat, %CheatLine{message: "", action: action, checks: checks}})
  end

  @doc "The session was deleted: its state goes."
  @spec clear(GenServer.server()) :: :ok
  def clear(server), do: update(server, &SessionState.clear/1)

  # ------------------------------------------------------------------------------------------------------ the process

  @impl GenServer
  @spec init(keyword()) :: {:ok, t(), {:continue, :prepare}}
  def init(opts) do
    Process.flag(:trap_exit, true)
    clock = Keyword.get(opts, :clock, fn -> System.system_time(:millisecond) end)

    tracker = %__MODULE__{
      session_id: Keyword.get(opts, :session_id, ""),
      room: Keyword.fetch!(opts, :room),
      events: Keyword.get(opts, :events),
      snapshots: Keyword.get(opts, :snapshots),
      lines: Keyword.get(opts, :lines),
      server_url: Keyword.fetch!(opts, :server_url),
      room_password: Keyword.get(opts, :room_password, fn -> nil end),
      on_key: Keyword.get(opts, :on_key, fn -> :ok end),
      state: %{SessionState.new(clock) | unkept: if(opts[:lines] && opts[:events], do: [])},
      second_ms: Keyword.get(opts, :second_ms, 1_000),
      timeout: Keyword.get(opts, :timeout, 30_000)
    }

    {:ok, tracker, {:continue, :prepare}}
  end

  @impl GenServer
  @spec handle_continue(:prepare, t()) :: {:noreply, t()}
  def handle_continue(:prepare, t) do
    t = prepare(t)
    _ = if t.events, do: send(self(), :follow)
    _ = send(self(), :connect)
    {:noreply, t}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), t()) :: {:reply, term(), t()}
  def handle_call({:get_and_update, fun}, _from, t) do
    {value, s} = fun.(t.state)
    {:reply, {:ok, value}, %{t | state: s}}
  rescue
    exception -> {:reply, {:raised, exception, __STACKTRACE__}, t}
  end

  def handle_call(:status, _from, t) do
    status = %{last_error: t.last_error, last_error_refused: t.last_error_refused, connected_once: t.connected_once}
    {:reply, status, t}
  end

  def handle_call({:handed_out, location}, _from, t) do
    t =
      if keep(t, "handout", Lines.handout_json(location)),
        do: put_state(t, &Feed.mark_handout_sent(&1, location)),
        else: put_state(t, &Feed.on_handout(&1, location))

    {:reply, :ok, t}
  end

  def handle_call({:cheat, %CheatLine{} = line}, _from, t) do
    written = keep(t, "cheat", Lines.cheat_json(line))

    t =
      cond do
        not written -> put_state(t, &Feed.on_cheat(&1, line))
        # Hinted at once, not only once its event is read back: the next hint of only the slot names another copy
        line.slot_hint != nil -> put_state(t, &Feed.on_slot_hint(&1, line.slot_hint))
        true -> t
      end

    {:reply, :ok, t}
  end

  @impl GenServer
  @spec handle_info(term(), t()) :: {:noreply, t()}
  def handle_info(:connect, t), do: {:noreply, connect(t)}
  def handle_info(:follow, t), do: {:noreply, follow(t)}

  def handle_info({:tracker_connection, pid, message}, t) do
    case Map.fetch(t.connections, pid) do
      {:ok, role} -> {:noreply, on_connection(t, pid, role, message)}
      :error -> {:noreply, t}
    end
  end

  def handle_info({:EXIT, pid, reason}, %__MODULE__{lines_from: pid} = t), do: {:noreply, filled(t, reason)}

  def handle_info({:EXIT, pid, reason}, t) do
    case Map.pop(t.connections, pid) do
      {nil, _connections} -> {:noreply, t}
      {role, connections} -> {:noreply, lost(%{t | connections: connections}, role, reason)}
    end
  end

  def handle_info({:secondary, slot, name, primary}, %__MODULE__{primary: primary} = t) when is_pid(primary),
    do: {:noreply, start_secondary(t, slot, name)}

  def handle_info(_message, t), do: {:noreply, t}

  # ------------------------------------------------------------------------------------------------ the history

  # The slots from `room.json` (the gateway writes it before each start of the game server), then the baseline
  defp prepare(t) do
    t =
      case room(t) do
        nil -> t
        room -> put_state(t, &SessionState.prepare(&1, room))
      end

    case baseline(t) do
      nil -> t
      text -> put_state(t, &(&1 |> Kept.load_saved(text) |> Kept.apply_saved()))
    end
  end

  defp room(t) do
    t.room.()
  rescue
    error ->
      Logger.warning("Could not read #{t.session_id}'s room.json: #{Exception.message(error)}")
      nil
  end

  defp baseline(%__MODULE__{snapshots: nil}), do: nil

  defp baseline(t) do
    t.snapshots.baseline(t.session_id)
  rescue
    error ->
      Logger.warning("Could not read #{t.session_id}'s history from before: #{Exception.message(error)}")
      nil
  end

  # The events after the baseline's end, in their order (none twice); the room's slots first, if not known yet
  defp follow(t) do
    t = if t.state.players == %{}, do: replay_room(t), else: t
    events = next_events(t)

    t =
      put_state(t, fn s ->
        Enum.reduce(events, s, &SessionState.on_server_event(&2, &1.id, &1.at_ms, &1.kind, &1.packet))
      end)

    # A batch may end before its 1,000 (its bytes): the next is read at once until none is left
    _ = Process.send_after(self(), :follow, if(events == [], do: t.second_ms, else: 0))
    if events == [], do: keep_lines(t), else: t
  end

  # The new lines into the database; not while their names aren't known or the older ones are filled in
  defp keep_lines(%__MODULE__{state: %{unkept: nil}} = t), do: t
  defp keep_lines(%__MODULE__{lines_from: pid} = t) when is_pid(pid), do: t

  defp keep_lines(%__MODULE__{lines_from: from, state: s} = t) do
    cond do
      not names_known?(s) -> t
      from == nil -> first_lines(t)
      s.unkept == [] -> t
      true -> write_lines(t)
    end
  rescue
    error ->
      Logger.warning("Could not keep #{t.session_id}'s feed: #{Exception.message(error)}")
      t
  end

  # The games' names and the keys' (the lock slot's data)
  defp names_known?(s), do: s.item_names != %{} and (s.lock_slots == %{} or s.locks != [])

  defp write_lines(%__MODULE__{state: s} = t) do
    :ok = t.lines.add(t.session_id, lines_of(s, Enum.reverse(s.unkept)))
    put_state(t, &%{&1 | unkept: []})
  end

  defp lines_of(s, events),
    do: s |> Output.feed_events(events) |> Stream.map(&(&1 |> ViewJson.feed_event() |> Ranges.line()))

  # None in the database yet: all there are, the ones no longer in memory from the session's events
  defp first_lines(t) do
    cond do
      t.lines.last(t.session_id) != nil ->
        keep_lines(%{t | lines_from: :start})

      t.state.events == [] ->
        t

      true ->
        %__MODULE__{lines: lines, events: events, session_id: id, state: s} = t
        %{t | lines_from: spawn_link(fn -> fill(lines, events, id, s) end)}
    end
  end

  defp fill(lines, events, id, s) do
    older = History.older(s, replayed(events, id, History.blank(s), s.server_cursor))
    :ok = lines.add(id, lines_of(s, older ++ SessionState.events(s)))
    Logger.info("The feed of #{id}: #{length(older)} older lines from its events")
  end

  defp replayed(events, id, s, last) do
    case Enum.filter(events.read_after(id, s.server_cursor), &(&1.id <= last)) do
      [] -> s
      batch -> replayed(events, id, History.replay(s, batch), last)
    end
  end

  # The lines since then are written next (one that is there already stays)
  defp filled(t, :normal), do: keep_lines(%{t | lines_from: :start})

  # Not tried again before the tracker's next start: the feed is what is in memory
  defp filled(t, reason) do
    Logger.warning("Could not fill in #{t.session_id}'s feed: #{inspect(reason)}")
    put_state(%{t | lines_from: nil}, &%{&1 | unkept: nil})
  end

  defp replay_room(t) do
    case room(t) do
      nil -> t
      room -> put_state(t, &(&1 |> SessionState.prepare(room) |> Kept.apply_saved()))
    end
  end

  defp next_events(t) do
    t.events.read_after(t.session_id, t.state.server_cursor)
  rescue
    error ->
      Logger.warning("Could not read #{t.session_id}'s events: #{Exception.message(error)}")
      []
  end

  # Kept among the session's events; `false`: there are none, or it failed
  defp keep(%__MODULE__{events: nil}, _kind, _payload), do: false

  defp keep(t, kind, payload) do
    :ok = t.events.append(t.session_id, SessionState.now(t.state), kind, payload)
    true
  rescue
    error ->
      Logger.warning("Could not keep #{t.session_id}'s #{kind}: #{Exception.message(error)}")
      false
  end

  # ------------------------------------------------------------------------------------------------ the connections

  defp connect(t) do
    url = t.server_url.()
    name = first_slot_name(t)

    cond do
      url == nil -> waiting(t, "the game server isn't running")
      name == nil -> waiting(t, "no slots known yet (waiting for its room.json)")
      true -> start_primary(t, name, url)
    end
  end

  defp first_slot_name(t) do
    case room(t) do
      nil -> nil
      room -> room |> Room.players() |> Enum.map(& &1.name) |> List.first()
    end
  end

  defp waiting(t, detail) do
    _ = Process.send_after(self(), :connect, @no_server_retry * t.second_ms)
    error(t, detail, false)
  end

  defp error(t, detail, refused) do
    _ = if detail != t.last_error, do: log_error(detail, refused)
    %{t | last_error: detail, last_error_refused: refused}
  end

  defp log_error(detail, true), do: Logger.warning("Server refused the connection: #{detail}")
  defp log_error(detail, false), do: Logger.warning("Connection problem: #{detail}")

  # The links' tags where the tracker hears them itself: MultiServer passes a Bounced packet on to the clients that
  # have one of its tags
  defp start_primary(t, name, url) do
    tags = if t.events, do: ["Tracker"], else: ["Tracker" | Feed.link_tags()]
    pid = start_connection(t, url, name, tags)
    %{t | primary: pid, primary_slot: nil, url: url, connections: Map.put(t.connections, pid, :primary)}
  end

  defp start_secondary(t, slot, name) do
    pid = start_connection(t, t.url, name, ["Tracker", "NoText"])
    %{t | connections: Map.put(t.connections, pid, {:secondary, slot, name})}
  end

  defp start_connection(t, url, name, tags) do
    password = t.room_password.() || ""
    opts = [owner: self(), url: url, name: name, tags: tags, password: password, timeout: t.timeout]
    {:ok, pid} = Connection.start_link(opts)
    pid
  end

  defp on_connection(t, pid, :primary, {:connected, room_info, connected}),
    do: primary_connected(t, pid, room_info, connected)

  defp on_connection(t, pid, {:secondary, slot, _name}, {:connected, _room_info, connected}) do
    t = put_state(t, &SessionState.on_connected(&1, slot, connected))
    %{scout(t, pid, slot, connected) | slot_backoff: Map.put(t.slot_backoff, slot, 1)}
  end

  defp on_connection(t, _pid, role, {:packets, packets}) do
    slot = if role == :primary, do: t.primary_slot, else: elem(role, 1)
    Enum.reduce(packets, t, &dispatch(&2, slot, role == :primary, &1))
  end

  defp primary_connected(t, pid, room_info, connected) do
    slot = Model.int!(connected, "slot")
    team = Model.int!(connected, "team")
    :ok = Connection.send_packets(pid, [%{"cmd" => "GetDataPackage", "games" => games(room_info)}])
    t = %{put_state(t, &connected_state(&1, room_info, slot, connected)) | primary_slot: slot}
    t = scout(t, pid, slot, connected)
    others = for p <- SessionState.players(t.state), p.slot != slot, do: {p.slot, p.name}
    :ok = notify(t, pid, team, Enum.map(others, &elem(&1, 0)) ++ [slot])
    Logger.info("Connected as tracker of #{t.session_id} (#{length(others) + 1} players)")
    t = %{t | last_error: nil, last_error_refused: false, connected_once: true, backoff: 1}
    Enum.reduce(others, t, fn {other, name}, t -> start_secondary(t, other, name) end)
  end

  defp games(room_info) do
    room_info
    |> Model.array("games")
    |> List.wrap()
    |> Enum.filter(&is_binary/1)
    |> Kernel.++(["Archipelago"])
    |> Enum.uniq()
    |> Enum.sort()
  end

  # Without a baseline before (the seed wasn't known then): now it is
  defp connected_state(s, room_info, slot, connected) do
    {s, new_seed} = SessionState.on_room_info(s, room_info)
    _ = if new_seed, do: Logger.info("Seed #{s.seed_name}")

    s
    |> SessionState.on_connected(slot, connected)
    |> Kept.apply_saved()
    |> SessionState.set_connected(true)
  end

  # The hints and client status of every slot, told when they change; the lock slots' data (it doesn't change)
  defp notify(t, pid, team, slots) do
    keys = Enum.map(slots, &"_read_hints_#{team}_#{&1}") ++ Enum.map(slots, &"_read_client_status_#{team}_#{&1}")
    lock_data = t.state |> Names.lock_slots() |> Enum.map(&"_read_slot_data_#{&1}")
    packets = [%{"cmd" => "SetNotify", "keys" => keys}, %{"cmd" => "Get", "keys" => keys ++ lock_data}]
    Connection.send_packets(pid, packets)
  end

  # What lies at every location of `slot` (its `Connected` lists them), without making hints of it
  defp scout(t, pid, slot, connected) do
    locations = Enum.uniq(Model.longs(connected, "checked_locations") ++ Model.longs(connected, "missing_locations"))

    if locations == [] do
      put_state(t, &SessionState.on_nothing_to_scout(&1, slot))
    else
      scouts = %{"cmd" => "LocationScouts", "locations" => locations, "create_as_hint" => 0}
      :ok = Connection.send_packets(pid, [scouts])
      t
    end
  end

  # A packet that can't be taken is passed over
  defp dispatch(t, slot, primary, packet) do
    t = put_state(t, &on_packet(&1, slot, {primary, primary and t.events == nil}, packet))
    _ = if packet["cmd"] == "ReceivedItems" and Names.lock_slot?(t.state, slot), do: t.on_key.()
    t
  rescue
    error ->
      Logger.warning("Passed over a #{packet["cmd"]} packet of #{t.session_id}: #{Exception.message(error)}")
      t
  end

  # `{primary, feed}`; with the gateway's events (`feed` false) the feed is taken from those, not heard here again
  defp on_packet(s, slot, _how, %{"cmd" => "ReceivedItems"} = p), do: SessionState.on_received_items(s, slot, p)
  defp on_packet(s, slot, _how, %{"cmd" => "RoomUpdate"} = p), do: SessionState.on_room_update(s, slot, p)
  defp on_packet(s, slot, _how, %{"cmd" => "Connected"} = p), do: SessionState.on_connected(s, slot, p)
  defp on_packet(s, slot, _how, %{"cmd" => "LocationInfo"} = p), do: SessionState.on_location_info(s, slot, p)
  defp on_packet(s, _slot, {_primary, true}, %{"cmd" => "PrintJSON"} = p), do: Feed.on_print_json(s, p)
  defp on_packet(s, _slot, {_primary, true}, %{"cmd" => "Bounced"} = p), do: Feed.on_bounced(s, p)
  defp on_packet(s, _slot, {true, _feed}, %{"cmd" => cmd} = p) when cmd in @room_packets, do: on_room_packet(s, p)
  defp on_packet(s, _slot, _how, _packet), do: s

  defp on_room_packet(s, %{"cmd" => "SetReply", "key" => key} = p) when is_binary(key),
    do: SessionState.on_set_reply(s, key, Map.get(p, "value"))

  defp on_room_packet(s, %{"cmd" => "Retrieved", "keys" => %{} = keys}),
    do: Enum.reduce(keys, s, fn {key, value}, s -> SessionState.on_set_reply(s, key, value) end)

  defp on_room_packet(s, %{"cmd" => "DataPackage"} = p), do: SessionState.on_data_package(s, p)
  defp on_room_packet(s, %{"cmd" => "RoomInfo"} = p), do: s |> SessionState.on_room_info(p) |> elem(0)
  defp on_room_packet(s, _packet), do: s

  defp lost(t, :primary, reason), do: primary_lost(t, reason)
  defp lost(t, {:secondary, slot, name}, _reason), do: secondary_lost(t, slot, name)

  defp primary_lost(t, reason) do
    {detail, refused} = describe(reason)
    t = error(t, detail, refused)

    # Its secondaries end with it
    secondaries = for {pid, {:secondary, _slot, _name}} <- t.connections, do: pid
    Enum.each(secondaries, &Connection.close/1)
    lost = if t.events == nil, do: &SessionState.on_connection_lost/1, else: &SessionState.on_tracker_disconnected/1

    _ = Process.send_after(self(), :connect, t.backoff * t.second_ms)
    t = put_state(%{t | primary: nil, primary_slot: nil, connections: %{}, slot_backoff: %{}}, lost)
    %{t | backoff: min(t.backoff * 2, @max_backoff)}
  end

  # Retries on its own while the primary connection lasts
  defp secondary_lost(%__MODULE__{primary: nil} = t, _slot, _name), do: t

  defp secondary_lost(t, slot, name) do
    Logger.info("Connection for slot #{name} ended")
    backoff = Map.get(t.slot_backoff, slot, 1)
    _ = Process.send_after(self(), {:secondary, slot, name, t.primary}, backoff * t.second_ms)
    %{t | slot_backoff: Map.put(t.slot_backoff, slot, min(backoff * 2, @max_backoff))}
  end

  defp describe({:shutdown, {:refused, errors}}), do: {Enum.join(errors, ", "), true}
  defp describe({:shutdown, reason}), do: {reason_text(reason), false}
  defp describe(reason), do: {reason_text(reason), false}

  defp reason_text(%{__exception__: true} = exception), do: Exception.message(exception)
  defp reason_text({:closed, code, ""}), do: "closed by the server (#{code})"
  defp reason_text({:closed, code, text}), do: "closed by the server (#{code}): #{text}"
  defp reason_text(:normal), do: "the connection ended"
  defp reason_text(reason), do: inspect(reason)

  defp put_state(t, fun), do: %{t | state: fun.(t.state)}
end
