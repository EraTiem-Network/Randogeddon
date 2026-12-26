defmodule Randogeddon.Tracker.Sessions.LiveSessionsTest do
  # LiveSessionsTest.kt, and the live sessions against a fake gateway (Req's `plug:`) and a stand-in MultiServer: the
  # running session gets a tracker, the finished one (with its archive) doesn't, one the gateway hasn't got and with
  # no archive isn't followed; the summary shows the session's own fields and changes with its state, and its poller
  # carries the change through the streams' PubSub. The stores are the test's (no database). Who plays what by their
  # account or by name (personIn): known_session_test.exs; which slots the pack's logic is asked about (packAsks):
  # locks_test.exs. The trackers, archives and streams are the application's names: not async
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.StateFixtures, only: [connected: 3]

  alias Plug.Conn
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Core.Stores.SessionTime.RunTime
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Live.Trackers
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Test.StandInMultiServer
  alias Randogeddon.Tracker.Web.Streams

  @moduletag :tmp_dir

  @room ~s({"seed_name":"1234","slots":[{"slot":1,"name":"Alice","game":"APQuest","type":1},) <>
          ~s({"slot":2,"name":"Bob","game":"APQuest","type":1},{"slot":3,"name":"Link","game":"APQuest","type":2}]})

  @archive ~s({"summary":{"title":"Quiet Fox","players":[{"slot":1,"name":"Ada-HK","status":"playing"}],) <>
             ~s("people":[{"name":"Ada","slots":[1]}]},"details":[],"finishedBy":"Ada"})

  # Alice: location 10 checked, 11 to 13 missing; Bob: 20 and 21 missing
  defp connected_frame("Alice"), do: JSON.encode!([connected(1, [10], [11, 12, 13])])
  defp connected_frame("Bob"), do: JSON.encode!([connected(2, [], [20, 21])])

  test "the tracker reaches MultiServer on the path of Randogeddon's own connections, which it doesn't announce" do
    assert TrackerService.server_url("gateway", 38_281) == "ws://gateway:38281/randogeddon-own"
    assert URI.parse(TrackerService.server_url("gateway", 38_281)).path == "/randogeddon-own"
  end

  test "a failed read of every session keeps what each one had, a read without it is none" do
    read = {:ok, %{"seed" => 2}}
    assert LiveSessions.for_seed(read, "seed", 1) == 2
    assert LiveSessions.for_seed(read, "other", 1) == nil
    assert LiveSessions.for_seed(:error, "seed", 1) == 1
    assert LiveSessions.for_seed(:error, "seed", nil) == nil
  end

  describe "against a gateway" do
    setup %{tmp_dir: root} do
      data = Path.join(root, "data")
      File.mkdir_p!(Path.join([data, "sessions", "brave-otter"]))
      File.write!(Path.join([data, "sessions", "brave-otter", "room.json"]), @room)
      server = start_supervised!({StandInMultiServer, test: self(), connected: &connected_frame/1})
      port = StandInMultiServer.port(server)

      env = %{"STATE_DIR" => Path.join(root, "state"), "DATA_DIR" => data, "GATEWAY_HOST" => "127.0.0.1"}
      {:ok, config} = Config.from_env(Map.put(env, "TRACKER_TITLE", "Friday Chaos"))

      start_supervised!(Trackers)
      start_supervised!({Phoenix.PubSub, name: Streams.pubsub()})
      start_supervised!(Streams)
      start_supervised!({Archives, state_dir: config.state_dir})
      :ok = Archives.remember("quiet-fox", @archive)

      options = [
        config: config,
        game_server: gateway(port),
        stores: stores(),
        tracker_options: [second_ms: 20, timeout: 5_000],
        refresh_ms: 0,
        logic_ms: 0,
        pack_ms: 0,
        keep_ms: 0
      ]

      start_supervised!({LiveSessions, options})
      # Called after its first refresh (at its start)
      :ok = LiveSessions.refresh()
      :ok
    end

    test "the running session gets a tracker, the finished one doesn't, one nobody has isn't followed" do
      assert Trackers.running() == ["brave-otter"]
      assert Enum.map(LiveSessions.all(), & &1.id) == ["brave-otter", "quiet-fox"]
      assert LiveSessions.get("gone-owl") == nil
      assert LiveSession.finished?(LiveSessions.get("quiet-fox"))
      refute LiveSession.finished?(LiveSessions.get("brave-otter"))
      assert LiveSessions.server_url(LiveSessions, "quiet-fox") == nil
      assert LiveSessions.room_password(LiveSessions, "brave-otter") == "harbour"

      # The login asks them as a directory; the archive's people are the finished one's players
      directory = LiveSessions.directory()
      assert directory.get.("brave-otter").id == "brave-otter"
      assert directory.get.("gone-owl") == nil
      assert directory.get.("quiet-fox").archived_people == [{"Ada", ["Ada-HK"]}]

      # Its archive as it was written, the statuses of before read as now
      archived = JSON.decode!(LiveViews.json(LiveSessions, LiveSessions.get("quiet-fox"), true))
      assert {archived["title"], archived["sessionId"]} == {"Quiet Fox", "quiet-fox"}
      assert [%{"status" => "online"}] = archived["players"]
    end

    test "the summary shows the session's own fields and changes with its state, its poller says so" do
      {alice, _connect} = connection_of("Alice")
      _bob = connection_of("Bob")
      live = LiveSessions.get("brave-otter")
      before = eventually(fn -> summary(live) end, &(&1["connected"] == true))

      assert before["sessionId"] == "brave-otter"
      assert before["title"] == "Friday Chaos"
      assert before["sessionTimeMs"] == 3_600_000
      assert before["createdAt"] == 1_766_131_200_000
      assert before["releaseMode"] == "auto"
      assert before["serverAsleep"] == false

      topic = Streams.topic("brave-otter")
      :ok = Phoenix.PubSub.subscribe(Streams.pubsub(), topic)
      {:ok, poller} = Streams.Poller.start_link({topic, fn -> LiveViews.version(LiveSessions, live) end})
      :ok = Streams.Poller.watch(poller, self())
      version = LiveViews.version(LiveSessions, live)

      send(alice, {:push, ~s([{"cmd":"RoomUpdate","checked_locations":[11]}])})

      assert_receive {:live_changed, ^topic}, 10_000
      assert LiveViews.version(LiveSessions, live) != version
      changed = summary(live)
      assert changed["totals"]["checked"] > before["totals"]["checked"]
    end
  end

  # A gateway with the running session's game server on the stand-in's `port` (not the finished one's, nor a third's)
  defp gateway(port) do
    listing = %{
      "sessions" => [
        %{
          "id" => "brave-otter",
          "state" => %{"status" => "running", "seed" => "AP_1234.zip", "since" => 1_766_217_600_000, "restarts" => 0},
          "port" => port,
          "roomPassword" => "harbour"
        }
      ]
    }

    plug = fn conn ->
      case {conn.method, conn.request_path} do
        {"GET", "/internal/sessions"} -> Conn.send_resp(conn, 200, JSON.encode!(listing))
        _other -> Conn.send_resp(conn, 404, "")
      end
    end

    GameServerClient.new("http://gateway.test/", "internal-token", plug: plug)
  end

  defp stores do
    records = [
      record("brave-otter", "1234", ~N[2025-12-19 08:00:00]),
      record("quiet-fox", "5678", ~N[2025-12-18 08:00:00]),
      record("gone-owl", "9012", ~N[2025-12-17 08:00:00])
    ]

    finished = %FinishState{finished_at: ~N[2025-12-18 20:00:00], finished_by: "Ada", due_at: nil, keep: false}

    [
      records: fn -> records end,
      times: fn -> %{"1234" => %RunTime{run_time_ms: 3_600_000, counted_until: nil}} end,
      setups: fn -> %{} end,
      finishes: fn -> %{"5678" => finished} end
    ]
  end

  defp record(id, seed, created_at),
    do: %SessionRecord{id: id, seed_name: seed, created_at: created_at, ap_version: "0.6.8", finished_at: nil}

  defp summary(live), do: JSON.decode!(LiveViews.json(LiveSessions, LiveSessions.get(live.id), true))

  defp connection_of(name) do
    assert_receive {:multi_server, :connect, socket, %{"name" => ^name} = connect}, 10_000
    {socket, connect}
  end

  # What `fun` gives once `ready` says so (asked again every 20 ms, 3 s at most)
  defp eventually(fun, ready, tries \\ 150) do
    value = fun.()

    cond do
      ready.(value) ->
        value

      tries == 0 ->
        flunk("Not there: #{inspect(value)}")

      true ->
        Process.sleep(20)
        eventually(fun, ready, tries - 1)
    end
  end
end
