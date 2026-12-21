defmodule Randogeddon.Gateway.SessionsTest do
  # The sessions' game servers (SessionsTest.kt): their ports, the limit, sleeping and waking. The game servers are a
  # shell script in place of MultiServer, started as ports (it says it listens on the port it got, takes console lines
  # and ends on /exit); their seeds are looked up through the shared folders' helper, as in the gateway
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.SessionSetup.IdleRules
  alias Randogeddon.Gateway.GameServer.Launch
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.Sessions

  @fake ~S"""
  echo "server listening on $1"
  while read line; do [ "$line" = "/exit" ] && exit 0; done
  """

  test "a game server gets a free port, its last one while nothing else listens there" do
    port = Sessions.free_port(nil, [])
    assert Sessions.free_port(port, []) == port
    # Taken by another game server, or by something else listening: another one
    assert Sessions.free_port(port, [port]) != port
    {:ok, socket} = :gen_tcp.listen(port, [])

    try do
      assert Sessions.free_port(port, []) != port
    after
      :gen_tcp.close(socket)
    end
  end

  test "a game server sleeps once it ran without players for the time set, unless kept running" do
    minutes = 60_000
    assert Sessions.sleeps_now?(:running, 0, 30 * minutes, 30, false)
    refute Sessions.sleeps_now?(:running, 0, 29 * minutes, 30, false)
    refute Sessions.sleeps_now?(:running, 1, 180 * minutes, 30, false)
    refute Sessions.sleeps_now?(:running, 0, 180 * minutes, 30, true)
    # 0: never
    refute Sessions.sleeps_now?(:running, 0, 180 * minutes, 0, false)
    # Only one that runs: not one starting, stopped or asleep already
    for status <- [:no_seed, :starting, :stopped, :crashed, :failed, :idle] do
      refute Sessions.sleeps_now?(status, 0, 180 * minutes, 30, false), "#{status} sleeps"
    end
  end

  describe "with game servers" do
    @describetag :tmp_dir
    @describetag :linux
    @describetag :shared_folder

    # Game servers of the sessions `ids`, at most `limit` at once; the `finished` ones are refused
    defp sessions(dir, ids, limit, finished \\ []) do
      fake = Path.join(dir, "fake.sh")
      File.write!(fake, @fake)

      for id <- ids do
        session = Path.join([dir, "sessions", id])
        File.mkdir_p!(session)
        File.touch!(Path.join(session, "AP_#{id}.zip"))
      end

      dirs = SessionDirs.new(dir)
      name = :"sessions_test_#{System.unique_integer([:positive])}"

      opts = [
        dirs: dirs,
        limit: fn -> limit end,
        game_server: fn id, session_dir, port -> game_server(id, session_dir, port, fake, finished) end,
        # Never asked here: no client connects
        passwords: fn room -> [room: room, read_passwords: fn _ -> %{} end, read_locked: fn _ -> MapSet.new() end] end,
        # In order from 40001, so the test knows them; its last one again while no other session has it
        port: fn last, taken -> port(last, taken) end,
        name: name
      ]

      _ = start_supervised!({Sessions, opts})
      {name, dirs}
    end

    # A room password of each start, as the Launcher gives it (the script reads it as a console line)
    defp game_server(id, dir, port, fake, finished) do
      [
        data_dir: dir,
        launch: fn _seed ->
          {:ok, %Launch{argv: [Integer.to_string(port.())], first_lines: ["room-#{id}"], room_password: "room-#{id}"}}
        end,
        refuse: fn _seed -> if id in finished, do: "its session is finished" end,
        spawner: {:command, ["sh", fake]},
        user: nil,
        seed_poll: 50,
        backoff: 50,
        max_backoff: 200,
        stop_timeout: 2_000
      ]
    end

    defp port(last, taken) when is_integer(last) do
      if MapSet.member?(taken, last), do: port(nil, taken), else: last
    end

    defp port(nil, taken), do: Enum.find(40_001..40_100, &(not MapSet.member?(taken, &1)))

    defp statuses(sessions), do: Enum.map(Sessions.all(sessions), &Sessions.state(&1).status)
    defp status(sessions, id), do: Sessions.state(Sessions.get(sessions, id)).status
    defp listed(sessions, key), do: Enum.map(Sessions.list(sessions), &Map.fetch!(&1, key))
    defp listed(sessions, id, key), do: sessions |> Sessions.list() |> Enum.find(&(&1.id == id)) |> Map.fetch!(key)

    defp await(sessions, id, wanted, tries \\ 250) do
      cond do
        status(sessions, id) == wanted -> :ok
        tries == 0 -> flunk("#{id} isn't #{wanted} within 5 s: #{status(sessions, id)}")
        true -> Process.sleep(20) == :ok and await(sessions, id, wanted, tries - 1)
      end
    end

    defp an_hour_ago(sessions, minutes \\ 60) do
      at = System.monotonic_time(:millisecond) - minutes * 60_000
      Enum.each(Sessions.all(sessions), &Sessions.put_idle_since(sessions, &1.id, at))
    end

    defp rules(keep_running), do: %IdleRules{keep_running: keep_running, hosted: MapSet.new(), direct: MapSet.new()}

    test "only as many run as the limit allows, each on a port of its own", %{tmp_dir: dir} do
      {sessions, dirs} = sessions(dir, ["brave-otter", "friday-chaos", "quiet-fox"], 2)

      # All asleep at the gateway's start; a limit of two: the third player's session stays asleep
      :ok = Sessions.sleep_all(sessions)
      assert statuses(sessions) == [:idle, :idle, :idle]
      assert Sessions.wake(sessions, "brave-otter") == true
      assert Sessions.wake(sessions, "friday-chaos") == true
      assert listed(sessions, :port) == [40_001, 40_002, nil]
      # The tracker gets each running one's room password with its port, for its own connections
      assert listed(sessions, :room_password) == ["room-brave-otter", "room-friday-chaos", nil]
      assert {:busy, _why} = Sessions.wake(sessions, "quiet-fox")
      assert status(sessions, "quiet-fox") == :idle
      assert {:error, {:busy, _why}} = Sessions.start(sessions, "quiet-fox")

      # Stopping one makes room, and frees its port for another
      assert {:ok, _state} = Sessions.stop(sessions, "brave-otter")
      assert {:ok, _state} = Sessions.start(sessions, "quiet-fox")
      :ok = await(sessions, "quiet-fox", :running)
      assert Sessions.get(sessions, "quiet-fox").port == 40_001
      assert listed(sessions, "brave-otter", :port) == nil
      assert listed(sessions, "brave-otter", :room_password) == nil
      assert Sessions.only_active(sessions) == nil
      assert Sessions.remove(sessions, "friday-chaos", true)
      assert Sessions.only_active(sessions).id == "quiet-fox"
      assert SessionDirs.ids(dirs) == ["brave-otter", "quiet-fox"]
      :ok = Sessions.stop_all(sessions)
    end

    test "finished sessions don't sleep and don't wake, and don't count", %{tmp_dir: dir} do
      ids = ["brave-otter", "calm-heron", "friday-chaos", "quiet-fox"]
      {sessions, _dirs} = sessions(dir, ids, 2, ["brave-otter", "calm-heron"])
      :ok = Sessions.sleep_all(sessions)
      assert statuses(sessions) == [:stopped, :stopped, :idle, :idle]
      assert Sessions.wake(sessions, "brave-otter") == false
      assert Sessions.wake(sessions, "friday-chaos") == true
      assert Sessions.wake(sessions, "quiet-fox") == true
      assert listed(sessions, :port) == [nil, nil, 40_001, 40_002]
      :ok = Sessions.stop_all(sessions)
    end

    test "without a limit every session runs", %{tmp_dir: dir} do
      ids = ["brave-otter", "friday-chaos", "quiet-fox"]
      {sessions, _dirs} = sessions(dir, ids, 0)
      :ok = Sessions.sleep_all(sessions)
      for id <- ids, do: assert(Sessions.wake(sessions, id) == true, "#{id} didn't wake")
      assert listed(sessions, :port) == [40_001, 40_002, 40_003]
      :ok = Sessions.stop_all(sessions)
    end

    test "one nobody plays on goes to sleep, but not with a player or kept running, and a stop keeps it from waking",
         %{tmp_dir: dir} do
      ids = ["brave-otter", "friday-chaos", "quiet-fox"]
      {sessions, _dirs} = sessions(dir, ids, 0)
      :ok = Sessions.sleep_all(sessions)
      for id <- ids, do: assert(Sessions.wake(sessions, id) == true, "#{id} didn't wake")
      # Each ran an hour; one has a player, one is kept running
      an_hour_ago(sessions)
      leave = Sessions.joined(sessions, "brave-otter")
      kept = fn session -> rules(session.id == "friday-chaos") end
      assert Sessions.sweep(sessions, 30, kept) == ["quiet-fox"]
      assert status(sessions, "quiet-fox") == :idle
      assert listed(sessions, "quiet-fox", :port) == nil
      # The player leaves: its time without players counts from now
      :ok = leave.()
      :ok = leave.()
      assert Sessions.get(sessions, "brave-otter").players == 0
      assert Sessions.sweep(sessions, 30, kept) == []
      Sessions.put_idle_since(sessions, "brave-otter", System.monotonic_time(:millisecond) - 31 * 60_000)
      assert Sessions.sweep(sessions, 30, kept) == ["brave-otter"]
      # A player wakes it again; a stop by hand keeps it from waking
      assert Sessions.wake(sessions, "quiet-fox") == true
      assert status(sessions, "quiet-fox") == :running
      assert {:ok, _state} = Sessions.stop(sessions, "brave-otter")
      assert status(sessions, "brave-otter") == :stopped
      assert Sessions.wake(sessions, "brave-otter") == false
      assert status(sessions, "brave-otter") == :stopped
      :ok = Sessions.stop_all(sessions)
    end

    test "a stop or a player between the sweep's look and its sleep is kept", %{tmp_dir: dir} do
      ids = ["brave-otter", "friday-chaos", "quiet-fox"]
      {sessions, _dirs} = sessions(dir, ids, 0)
      :ok = Sessions.sleep_all(sessions)
      for id <- ids, do: assert(Sessions.wake(sessions, id) == true, "#{id} didn't wake")
      an_hour_ago(sessions)
      test = self()

      # While the sweep asks the database: an Administrator stops one, a player joins another
      meanwhile = fn session ->
        case session.id do
          "brave-otter" -> {:ok, _state} = Sessions.stop(sessions, session.id)
          "friday-chaos" -> send(test, {:leave, Sessions.joined(sessions, session.id)})
          _other -> :ok
        end

        rules(false)
      end

      assert Sessions.sweep(sessions, 30, meanwhile) == ["quiet-fox"]
      assert status(sessions, "brave-otter") == :stopped
      assert status(sessions, "friday-chaos") == :running
      # The stopped one doesn't wake for the next player
      assert Sessions.wake(sessions, "brave-otter") == false
      assert status(sessions, "brave-otter") == :stopped
      assert_received {:leave, leave}
      :ok = leave.()
      :ok = Sessions.stop_all(sessions)
    end
  end
end
