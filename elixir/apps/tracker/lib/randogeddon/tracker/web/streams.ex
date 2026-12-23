defmodule Randogeddon.Tracker.Web.Streams do
  @moduledoc """
  A session's live stream (Streams.kt): server-sent events of its summary, one (`event: state`) whenever it changes,
  a keepalive comment while nothing does (every 15 s: an idle proxy would cut it), until the client goes or its login
  (or share link) no longer holds, looked at every 30 s. As a chunked response (`text/event-stream`).

  Whether a session changed is one poller's per session (`Randogeddon.Tracker.Web.Streams.Poller`, Kotlin's
  `changes`): it looks at its version every 750 ms while someone follows it (and 5 s after the last one went, so a
  page that reloads finds it running) and tells its streams through `Phoenix.PubSub` (`pubsub/0`, topic
  `live:<id>`): the work grows with the sessions watched, not with their viewers; a burst of changes (a release)
  becomes one update.

  How many streams one account (or, for a share link's, one address) has open at once is counted (`counted/3`): 20
  per account; for an address as many as the Administrators set (0: no limit).

  As a supervisor: the pollers' registry, the pollers' supervisor, and the open streams' counts (a table of its own).
  """

  use Supervisor

  import Plug.Conn

  alias Randogeddon.Tracker.Web.Streams.Poller

  @pubsub Randogeddon.Tracker.PubSub
  @pollers __MODULE__.Pollers
  @followers __MODULE__.Followers
  @open __MODULE__.Open

  @max 20
  @tick_ms 5_000
  @keepalive_ms 15_000
  @login_check_ms 30_000

  @doc "The streams' PubSub (started with the tracker, before the live sessions' streams)."
  @spec pubsub() :: atom()
  def pubsub, do: @pubsub

  @doc "How many streams one account has open at once."
  @spec max_streams() :: pos_integer()
  def max_streams, do: @max

  @doc "The topic of session `id`'s changes."
  @spec topic(String.t()) :: String.t()
  def topic(id), do: "live:" <> id

  @doc "The pollers' registry and supervisor and the open streams' table (`opts` aren't read)."
  @spec start_link(keyword()) :: Supervisor.on_start()
  def start_link(opts \\ []), do: Supervisor.start_link(__MODULE__, opts, name: __MODULE__)

  @impl Supervisor
  @spec init(keyword()) :: {:ok, {Supervisor.sup_flags(), [Supervisor.child_spec()]}}
  def init(_opts) do
    _open = :ets.new(@open, [:named_table, :set, :public, write_concurrency: true])

    children = [
      {Registry, keys: :unique, name: @pollers},
      {DynamicSupervisor, name: @followers, strategy: :one_for_one}
    ]

    Supervisor.init(children, strategy: :rest_for_one)
  end

  @doc """
  Runs `fun` as one of `key`'s streams (an account's ID, or `watch:` and an address); not at all (`nil`) if `key` has
  `max` open already (0: as many as they like).
  """
  @spec counted(String.t(), non_neg_integer(), (-> result)) :: result | nil when result: term()
  def counted(key, max \\ @max, fun) do
    mine = :ets.update_counter(@open, key, {2, 1}, {key, 0})

    try do
      if max > 0 and mine > max, do: nil, else: fun.()
    after
      :ok = uncount(key)
    end
  end

  defp uncount(key) do
    _ = if :ets.update_counter(@open, key, {2, -1}) <= 0, do: :ets.delete_object(@open, {key, 0})
    :ok
  end

  @doc "How many streams `key` has open now."
  @spec open(String.t()) :: non_neg_integer()
  def open(key) do
    case :ets.lookup(@open, key) do
      [{^key, count}] -> count
      [] -> 0
    end
  end

  @doc """
  Answers `conn` with session `id`'s stream: its summary (`json`, asked anew for each event) at once and whenever
  its version (`version`, asked by its poller) changes, until the client goes or `still_allowed` (asked every 30 s)
  says no more, or `json` has none any more (`nil`: the session went). The answer's connection is the caller's process until then.
  """
  @spec follow(Plug.Conn.t(), String.t(), (-> term()), (-> String.t() | nil), (-> boolean())) :: Plug.Conn.t()
  def follow(conn, id, version, json, still_allowed) do
    topic = topic(id)
    :ok = Phoenix.PubSub.subscribe(@pubsub, topic)
    :ok = watch(topic, version, self(), 3)

    try do
      conn = conn |> put_resp_content_type("text/event-stream", nil) |> send_chunked(200)
      now = now()
      stream = %{conn: conn, topic: topic, json: json, allowed: still_allowed, sent_at: now, checked_at: now}

      stream |> send_state() |> next_loop()
    after
      :ok = Phoenix.PubSub.unsubscribe(@pubsub, topic)
    end
  end

  @doc "A stream that isn't let open (too many at once): an empty one."
  @spec refused(Plug.Conn.t()) :: Plug.Conn.t()
  def refused(conn), do: conn |> put_resp_content_type("text/event-stream", nil) |> send_chunked(200)

  defp loop(%{topic: topic} = stream) do
    receive do
      {:live_changed, ^topic} ->
        :ok = drain(topic)
        stream |> send_state() |> next()
    after
      @tick_ms -> next({:ok, stream})
    end
  end

  # The stream goes on: its login looked at when that is due, a keepalive when nothing was sent for a while
  defp next({:closed, stream}), do: stream.conn

  defp next({:ok, stream}) do
    now = now()

    cond do
      now - stream.checked_at >= @login_check_ms and not stream.allowed.() -> stream.conn
      now - stream.sent_at >= @keepalive_ms -> stream |> checked(now) |> send_event(": keepalive\n\n") |> next_loop()
      true -> loop(checked(stream, now))
    end
  end

  defp next_loop({:ok, stream}), do: loop(stream)
  defp next_loop({:closed, stream}), do: stream.conn

  defp checked(stream, now) do
    if now - stream.checked_at >= @login_check_ms, do: %{stream | checked_at: now}, else: stream
  end

  # Changes heard meanwhile are one update
  defp drain(topic) do
    receive do
      {:live_changed, ^topic} -> drain(topic)
    after
      0 -> :ok
    end
  end

  # Its summary now; none any more (the session went): the stream ends
  defp send_state(stream) do
    case stream.json.() do
      nil -> {:closed, stream}
      json -> send_event(stream, "data: " <> json <> "\nevent: state\n\n")
    end
  end

  defp send_event(stream, text) do
    case chunk(stream.conn, text) do
      {:ok, conn} -> {:ok, %{stream | conn: conn, sent_at: now()}}
      {:error, _closed} -> {:closed, stream}
    end
  end

  defp now, do: System.monotonic_time(:millisecond)

  # The session's poller (started where none runs) is told of this stream; a poller just stopping is started again
  defp watch(topic, version, pid, tries) do
    Poller.watch(poller(topic, version), pid)
  catch
    :exit, _stopped when tries > 1 -> watch(topic, version, pid, tries - 1)
  end

  defp poller(topic, version) do
    case Registry.lookup(@pollers, topic) do
      [{pid, _value}] -> pid
      [] -> start_poller(topic, version)
    end
  end

  defp start_poller(topic, version) do
    case DynamicSupervisor.start_child(@followers, {Poller, {topic, version}}) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
    end
  end

  @doc false
  @spec via(String.t()) :: {:via, module(), {atom(), String.t()}}
  def via(topic), do: {:via, Registry, {@pollers, topic}}

  defmodule Poller do
    @moduledoc """
    One session's poller (LiveSessions.kt's `changes`): its version every 750 ms (`version`), a change told to its
    streams (`{:live_changed, topic}` on the streams' PubSub); it stops 5 s after its last stream went.
    """

    use GenServer, restart: :temporary

    alias Randogeddon.Tracker.Web.Streams

    @poll_ms 750
    @linger_ms 5_000

    @doc "The poller of `topic`, with its session's `version`."
    @spec start_link({String.t(), (-> term())}) :: GenServer.on_start()
    def start_link({topic, version}), do: GenServer.start_link(__MODULE__, {topic, version}, name: Streams.via(topic))

    @doc "`pid`'s stream follows the poller's session (until it ends)."
    @spec watch(pid(), pid()) :: :ok
    def watch(poller, pid), do: GenServer.call(poller, {:watch, pid})

    @impl GenServer
    @spec init({String.t(), (-> term())}) :: {:ok, map()}
    def init({topic, version}) do
      _timer = Process.send_after(self(), :poll, @poll_ms)
      {:ok, %{topic: topic, version: version, last: looked(version, nil), watchers: %{}, idle_since: now()}}
    end

    @impl GenServer
    @spec handle_call({:watch, pid()}, GenServer.from(), map()) :: {:reply, :ok, map()}
    def handle_call({:watch, pid}, _from, state) do
      {:reply, :ok, %{state | watchers: Map.put(state.watchers, Process.monitor(pid), pid)}}
    end

    @impl GenServer
    @spec handle_info(term(), map()) :: {:noreply, map()} | {:stop, :normal, map()}
    def handle_info(:poll, state) do
      version = looked(state.version, state.last)

      _ = if version != state.last, do: tell(state.topic)

      if state.watchers == %{} and now() - state.idle_since >= @linger_ms do
        {:stop, :normal, state}
      else
        _timer = Process.send_after(self(), :poll, @poll_ms)
        {:noreply, %{state | last: version}}
      end
    end

    def handle_info({:DOWN, ref, :process, _pid, _reason}, state) do
      watchers = Map.delete(state.watchers, ref)
      {:noreply, %{state | watchers: watchers, idle_since: if(watchers == %{}, do: now(), else: state.idle_since)}}
    end

    def handle_info(_message, state), do: {:noreply, state}

    defp tell(topic), do: Phoenix.PubSub.broadcast(Streams.pubsub(), topic, {:live_changed, topic})

    # The version now; the last one where it can't be looked at (the session went)
    defp looked(version, last) do
      version.()
    rescue
      _problem -> last
    catch
      :exit, _gone -> last
    end

    defp now, do: System.monotonic_time(:millisecond)
  end
end
