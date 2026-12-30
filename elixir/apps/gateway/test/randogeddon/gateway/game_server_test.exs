defmodule Randogeddon.Gateway.GameServerTest do
  # The supervision with small shell scripts in place of MultiServer, started as ports (the `{:command, ...}` spawner):
  # they say "server listening", echo console lines, save and end on /exit, and crash on `crash`. The seeds are looked
  # up through the shared folders' helper, as in the gateway
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.GameServer.Launch
  alias Randogeddon.Gateway.GameServerState
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.SeedFiles

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  @scripts %{
    "fake.sh" => ~S"""
    echo "serving $1"
    echo "server listening on 0.0.0.0:38282"
    while read line; do
      echo "console: $line"
      [ "$line" = "/exit" ] && { echo "saved"; exit 0; }
      [ "$line" = "crash" ] && exit 3
    done
    """,
    # A MultiServer that can't serve its seed: it ends with an error right away, every time
    "broken.sh" => ~S"""
    echo "serving $1"
    exit 2
    """,
    # One that doesn't end on /exit (hung, or a slow save), with a process of its own
    "deaf.sh" => ~S"""
    sleep 600 &
    echo "child $!"
    echo "server listening on 0.0.0.0:38282"
    while read line; do echo "console: $line"; done
    sleep 600
    """,
    # One that writes a line of a MiB (as a client's packet in MultiServer's log can be)
    "long.sh" => ~S"""
    echo "server listening on 0.0.0.0:38282"
    head -c 1048576 /dev/zero | tr '\0' 'a'
    echo
    echo "after the long one"
    while read line; do [ "$line" = "/exit" ] && exit 0; done
    """,
    # One whose save can't be read: as serve.py, it keeps a copy, says so on its last line and ends
    "broken-save.sh" => ~S"""
    echo "serving $1"
    touch "$(dirname "$0")/AP_1.apsave.broken-$(date +%Y%m%d-%H%M%S%N)"
    echo "[randogeddon-save] The save AP_1.apsave can't be read (EOFError: cut off): kept as it is"
    exit 3
    """,
    # One that takes its room password from its first console line (as serve.py does) and names it, as MultiServer
    # and a world may; and says its out-of-memory score
    "room.sh" => ~S"""
    read room
    echo "oom $(cat /proc/$$/oom_score_adj)"
    echo "Hosting game at 0.0.0.0:38282 (Password: $room)"
    echo "server listening on 0.0.0.0:38282"
    echo "a world prints $room"
    while read line; do
      echo "console: $line"
      [ "$line" = "/exit" ] && exit 0
    done
    """
  }

  setup %{tmp_dir: dir} do
    Enum.each(@scripts, fn {name, script} -> File.write!(Path.join(dir, name), script) end)
    :ok
  end

  defp server(dir, opts \\ []) do
    test = self()
    script = Path.join(dir, Keyword.get(opts, :script, "fake.sh"))

    {:ok, server} =
      GameServer.start_link(
        data_dir: dir,
        launch: Keyword.get(opts, :launch, fn seed -> {:ok, %Launch{argv: [Path.basename(seed)]}} end),
        prepare: fn seed -> send(test, {:prepared, Path.basename(seed)}) end,
        refuse: Keyword.get(opts, :refuse, fn _seed -> nil end),
        on_ended: fn seed -> send(test, {:ended, seed}) end,
        keep: Keyword.get(opts, :keep, fn -> :ok end),
        keep_every: Keyword.get(opts, :keep_every, 300_000),
        spawner: Keyword.get(opts, :spawner, {:command, ["sh", script]}),
        user: nil,
        seed_poll: 50,
        backoff: 50,
        max_backoff: 200,
        stop_timeout: Keyword.get(opts, :stop_timeout, 2_000)
      )

    server
  end

  defp seed(dir, name \\ "AP_1.zip"), do: File.touch!(Path.join(dir, name))

  defp texts(server), do: Enum.map(GameServer.log(server, 0).lines, & &1.text)

  # What it did, for a failure's message (timing differs on a busy build machine)
  defp seen(server), do: "state #{inspect(GameServer.state(server))}, log: #{Enum.join(texts(server), " | ")}"

  defp await_status(server, status) do
    await(server, fn -> GameServer.state(server).status == status end, "status #{status}")
  end

  defp await_line(server, text) do
    await(server, fn -> Enum.any?(texts(server), &String.contains?(&1, text)) end, "a line with #{inspect(text)}")
  end

  defp await(server, check, what, tries \\ 250) do
    cond do
      check.() -> :ok
      tries == 0 -> flunk("no #{what} within 5 s; #{seen(server)}")
      true -> Process.sleep(20) == :ok and await(server, check, what, tries - 1)
    end
  end

  # Whether process os_pid has ended within about 5 s (gone, or a zombie nobody collected yet)
  defp ended_soon?(os_pid, tries \\ 250)
  defp ended_soon?(_os_pid, 0), do: false

  defp ended_soon?(os_pid, tries) do
    case File.read("/proc/#{os_pid}/stat") do
      {:error, _} -> true
      {:ok, stat} -> zombie?(stat) or (Process.sleep(20) == :ok and ended_soon?(os_pid, tries - 1))
    end
  end

  defp zombie?(stat) do
    [state | _] = stat |> String.split(")") |> List.last() |> String.split()
    state in ["Z", "X"]
  end

  test "a stop right after a start ends it, also before its process is there", %{tmp_dir: dir} do
    seed(dir)

    for _ <- 1..20 do
      server = server(dir)
      assert GameServer.start(server) == :ok
      assert GameServer.stop(server) == :ok
      assert GameServer.state(server).status == :stopped
      GenServer.stop(server)
    end
  end

  test "a refused seed (its session is finished) stays stopped, and is asked about on every start", %{tmp_dir: dir} do
    {:ok, finished} = Agent.start_link(fn -> true end)
    server = server(dir, refuse: fn _seed -> if Agent.get(finished, & &1), do: "its session is finished" end)
    seed(dir)
    assert GameServer.start(server) == :ok
    # Stopped as soon as the start returns: it never counts as starting (and takes no port)
    assert GameServer.state(server).status == :stopped
    await_line(server, "Not starting AP_1.zip: its session is finished")
    Agent.update(finished, fn _ -> false end)
    assert GameServer.start(server) == :ok
    await_status(server, :running)
    assert GameServer.stop(server) == :ok
  end

  test "waits for a seed, then runs the newest one", %{tmp_dir: dir} do
    server = server(dir)
    assert GameServer.start(server) == :ok
    await_status(server, :no_seed)

    # The newer one first, its time set: a look between the two (every 50 ms) can't see the older one alone, and
    # their times differ however fast they are written
    now = System.os_time(:second)
    File.touch!(Path.join(dir, "AP_2.zip"), now)
    File.touch!(Path.join(dir, "AP_1.zip"), now - 60)
    await_status(server, :running)
    assert GameServer.state(server).seed == "AP_2.zip"
    assert_received {:prepared, "AP_2.zip"}
    refute_received {:prepared, _other}
    await_line(server, "serving AP_2.zip")
    assert GameServer.stop(server) == :ok
  end

  test "console commands reach the server and show in the log", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir)
    assert GameServer.start(server) == :ok
    await_status(server, :running)

    assert GameServer.command(server, "/players")
    await_line(server, "console: /players")
    assert "> /players" in Enum.map(texts(server), &String.replace_prefix(&1, "[gateway] ", ""))
    assert GameServer.stop(server) == :ok
  end

  test "each start's room password goes in on its console, is there to hand out, and never in the log", %{
    tmp_dir: dir
  } do
    seed(dir)
    room = "r00m-9f2c4e1a"
    launch = fn seed -> {:ok, %Launch{argv: [Path.basename(seed)], first_lines: [room], room_password: room}} end
    server = server(dir, script: "room.sh", launch: launch)
    assert GameServer.start(server) == :ok
    await_status(server, :running)
    # For the relay, the gateway's listener and the tracker
    assert GameServer.room_password(server) == room
    await_line(server, "a world prints")
    # Raised as it started: when the container's memory is full, the kernel ends it before the gateway
    await_line(server, "oom #{ProcessUser.oom_game_server()}")
    lines = texts(server)
    refute Enum.any?(lines, &String.contains?(&1, room)), inspect(lines)
    assert "a world prints ***" in lines
    assert Enum.any?(lines, &String.ends_with?(&1, "(Password: ***)")), inspect(lines)

    # A manager's console sets neither it nor a server password (for `!admin`): not passed on, the log says so
    assert GameServer.command(server, "/option password open")
    assert GameServer.command(server, "/option server_password hunter2")
    assert GameServer.command(server, "/say hi")
    await_line(server, "console: /say hi")
    later = texts(server)
    refute Enum.any?(later, &(&1 =~ "console: /option" or &1 =~ "hunter2")), inspect(later)
    assert Enum.any?(later, &(&1 =~ "Not passed on")), inspect(later)
    assert GameServer.stop(server) == :ok
    assert GameServer.room_password(server) == nil
  end

  test "its save is kept again and again while it runs, one at a time, and never after its end", %{tmp_dir: dir} do
    seed(dir)
    test = self()

    keep = fn ->
      send(test, {:keeping, self()})
      receive do: (:go -> :ok)
    end

    server = server(dir, keep: keep, keep_every: 20)
    assert GameServer.start(server) == :ok
    await_status(server, :running)
    assert_receive {:keeping, first}, 2_000
    refute_receive {:keeping, _second}, 100
    send(first, :go)
    assert_receive {:keeping, second}, 2_000

    # One still at it is over before the end is told
    ref = Process.monitor(second)
    assert GameServer.stop(server) == :ok
    assert_received {:DOWN, ^ref, :process, _pid, :killed}
    assert_received {:ended, "AP_1.zip"}
    refute_receive {:keeping, _third}, 100
  end

  test "a stop saves and stays stopped, a start brings it back", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir)
    assert GameServer.start(server) == :ok
    await_status(server, :running)

    assert GameServer.stop(server) == :ok
    assert GameServer.state(server).status == :stopped
    await_line(server, "saved")
    refute GameServer.command(server, "/players")
    Process.sleep(300)
    assert GameServer.state(server).status == :stopped

    assert GameServer.start(server) == :ok
    await_status(server, :running)
    assert GameServer.stop(server) == :ok
  end

  test "a crash restarts it after a pause", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir)
    assert GameServer.start(server) == :ok
    await_status(server, :running)

    assert GameServer.command(server, "crash")
    await_line(server, "exit code 3")
    await_status(server, :running)
    assert %GameServerState{restarts: 1, last_exit_code: 3} = GameServer.state(server)
    assert GameServer.stop(server) == :ok
  end

  test "one that crashes again and again right after its start gives up, and a start tries again", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir, script: "broken.sh")
    assert GameServer.start(server) == :ok
    # 5 quick crashes in a row (the pauses between: 50, 100, 200, 200 ms)
    await_status(server, :failed)
    state = GameServer.state(server)
    # The 4 restarts between them: the last crash isn't followed by one
    assert state.restarts == 4, seen(server)
    assert state.last_exit_code == 2, seen(server)
    refute GameServerState.save_unreadable?(state), seen(server)
    assert Enum.any?(texts(server), &(&1 =~ "stays stopped until it is started again")), seen(server)
    # It stays so: no more starts by itself
    Process.sleep(500)
    assert %GameServerState{status: :failed, restarts: 4} = GameServer.state(server)
    # A start (an admin's) runs it again, with the count from the start
    assert GameServer.start(server) == :ok
    await_status(server, :failed)
    assert GameServer.state(server).restarts == 4, seen(server)
    assert GameServer.stop(server) == :ok
    assert GameServer.state(server).status == :stopped
  end

  test "one whose save can't be read fails at once, its line kept as its own, and only a few copies stay", %{
    tmp_dir: dir
  } do
    seed(dir)
    # Copies of before: the newest few stay
    for i <- 1..5, do: File.touch!(Path.join(dir, "AP_1.apsave.broken-2026010#{i}-000000"), 1_000 * i)
    server = server(dir, script: "broken-save.sh")
    assert GameServer.start(server) == :ok
    await_status(server, :failed)
    # Once, not five quick crashes: never started again, and the panel tells it from one that gave up
    state = GameServer.state(server)
    assert state.restarts == 0
    assert state.last_exit_code == GameServerState.save_unreadable_exit()
    assert GameServerState.save_unreadable?(state)
    lines = texts(server)
    # The panel's reason: its last line that isn't the gateway's
    assert lines |> Enum.reject(&String.starts_with?(&1, "[gateway]")) |> List.last() ==
             "[randogeddon-save] The save AP_1.apsave can't be read (EOFError: cut off): kept as it is"

    assert Enum.any?(lines, &(&1 =~ "its save can't be read" and &1 =~ "stays stopped")), inspect(lines)
    # The three newest of before (pruned before the start), and its own
    copies = SeedFiles.broken_saves(dir)
    assert MapSet.size(copies) == SeedFiles.broken_saves_kept() + 1, inspect(copies)
    refute "AP_1.apsave.broken-20260101-000000" in copies
    assert "AP_1.apsave.broken-20260105-000000" in copies
    assert SeedFiles.save_file?("AP_1.apsave.bak") and SeedFiles.save_file?("AP_1.apsave.tmp")
    assert copies |> Enum.at(0) |> SeedFiles.save_file?()
    assert GameServer.stop(server) == :ok
  end

  test "Archipelago's item cheat stays off, the console doesn't turn it on", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir)
    assert GameServer.start(server) == :ok
    await_status(server, :running)
    assert GameServer.command(server, "/option item_cheat true")
    assert GameServer.command(server, "/say hi")
    await_line(server, "console: /say hi")
    lines = texts(server)
    refute Enum.any?(lines, &(&1 =~ "console: /option")), inspect(lines)
    assert Enum.any?(lines, &(&1 =~ "item cheat" and &1 =~ "Not passed on")), inspect(lines)
    assert GameServer.stop(server) == :ok
  end

  test "one that had to be killed ends like any other, with the processes it started", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir, script: "deaf.sh", stop_timeout: 300)
    assert GameServer.start(server) == :ok
    await_status(server, :running)
    await_line(server, "child ")
    "child " <> child = Enum.find(texts(server), &String.starts_with?(&1, "child "))

    assert Task.await(Task.async(fn -> GameServer.stop(server) end), 5_000) == :ok
    await_line(server, "killing it")
    assert GameServer.state(server).status == :stopped
    assert_receive {:ended, "AP_1.zip"}, 1_000
    refute_receive {:ended, _again}, 200
    # Its own process went with it
    assert ended_soon?(child |> String.trim() |> String.to_integer())
  end

  test "one that can't be started counts as a crash, and fails in the end", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir, spawner: {:command, [Path.join(dir, "no-such-program")]})
    assert GameServer.start(server) == :ok
    await_status(server, :failed)
    assert Enum.any?(texts(server), &(&1 =~ "Can't start the game server on AP_1.zip")), seen(server)
    assert GameServer.state(server).last_exit_code == -1
    assert GameServer.stop(server) == :ok
  end

  test "a line of a MiB is kept cut, and the ones after it come", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir, script: "long.sh")
    assert GameServer.start(server) == :ok
    await_line(server, "after the long one")
    assert [long] = Enum.filter(texts(server), &String.starts_with?(&1, "aaaa"))
    assert String.length(long) == Processes.max_log_line()
    assert GameServer.stop(server) == :ok
  end

  test "sleep and a player's start look at the state in their turn", %{tmp_dir: dir} do
    seed(dir)
    server = server(dir)
    # Stopped by an admin meanwhile: the sweep's sleep (only a running one) and a player's start (only a sleeping
    # one) leave it stopped
    refute GameServer.sleep(server, "Asleep", &(&1.status == :running))
    assert GameServer.start(server, true) == :ok
    assert GameServer.state(server).status == :stopped
    # Asleep (the gateway's start): a player's start runs it
    assert GameServer.sleep(server, "Asleep")
    assert GameServer.state(server).status == :idle
    assert "[gateway] Asleep" in texts(server)
    assert GameServer.start(server, true) == :ok
    await_status(server, :running)
    # Asleep again while it runs: ended as by a stop, a player's start brings it back
    assert GameServer.sleep(server, "Nobody plays")
    assert GameServer.state(server).status == :idle
    await_line(server, "saved")
    assert GameServer.start(server, true) == :ok
    await_status(server, :running)
    assert GameServer.stop(server) == :ok
  end

  test "a game server's process that ends leaves no game server behind", %{tmp_dir: dir} do
    seed(dir)
    Process.flag(:trap_exit, true)
    server = server(dir, script: "deaf.sh")
    assert GameServer.start(server) == :ok
    await_line(server, "child ")
    "child " <> child = Enum.find(texts(server), &String.starts_with?(&1, "child "))
    Process.exit(server, :kill)
    assert ended_soon?(child |> String.trim() |> String.to_integer())
  end

  test "where the gateway's own connections and the players' reach a game server" do
    assert GameServer.own_url(38_282) == "ws://localhost:38282/randogeddon-own"
    assert GameServer.player_url(38_282) == "ws://localhost:38282"
    assert GameServer.save_refused() == "[randogeddon-save] "
  end
end
