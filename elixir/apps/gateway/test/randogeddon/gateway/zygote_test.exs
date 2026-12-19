defmodule Randogeddon.Gateway.ZygoteTest do
  # The zygote (archipelago/zygote.py, run by python3; in the image's elixir-tests stage the file is copied beside
  # elixir/) with a stand-in for serve.py's module, and game servers forked from it: through Zygote's protocol
  # alone, and run by a GameServer. Not async: a test puts a secret into the gateway's environment
  use ExUnit.Case, async: false

  alias Randogeddon.Gateway.GameServer
  alias Randogeddon.Gateway.GameServer.Launch
  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser
  alias Randogeddon.Gateway.Zygote

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :python

  @zygote Path.expand("../../../../../../archipelago/zygote.py", __DIR__)

  # serve.py's stand-in: its room password as its first console line, what it was given, then its console until the
  # end it is told (as fake.sh in GameServerTest)
  @stand_in ~S'''
  import gc
  import os
  import sys


  def main():
      room = sys.stdin.readline().strip()
      print("serving " + " ".join(sys.argv[1:]), flush=True)
      print("Hosting game at 0.0.0.0:38282 (Password: %s)" % room, flush=True)
      print("frozen %d" % gc.get_freeze_count(), flush=True)
      print("hints " + os.environ.get("AP_POINT_HINTS", "-"), flush=True)
      print("secret " + os.environ.get("RANDOGEDDON_TEST_SECRET", "-"), flush=True)
      print("own session %s" % (os.getsid(0) == os.getpid()), flush=True)
      with open("/proc/self/oom_score_adj") as file:
          print("oom " + file.read().strip(), flush=True)
      print("server listening on 0.0.0.0:38282", flush=True)
      print("a world prints " + room, flush=True)
      while True:
          line = sys.stdin.readline()
          if not line:
              return
          line = line.strip()
          print("console: " + line, flush=True)
          if line == "/exit":
              print("saved", flush=True)
              raise SystemExit(0)
          if line == "crash":
              raise SystemExit(3)
  '''

  setup %{tmp_dir: dir} do
    File.write!(Path.join(dir, "stand_in_serve.py"), @stand_in)

    opts = [python: "python3", home: dir, script: @zygote, serve: "stand_in_serve", preload: [], user: nil]
    zygote = start_supervised!({Zygote, [{:version, "test"} | opts]})
    %{zygote: zygote, dir: dir}
  end

  # A socket of the test's own, where a forked game server connects (a short path: at most 107 bytes)
  defp listen do
    path = Path.join(System.tmp_dir!(), "rg-zygote-test-#{System.unique_integer([:positive])}")
    {:ok, listen} = :gen_tcp.listen(0, [:binary, active: false, packet: :line, ifaddr: {:local, path}])
    on_exit(fn -> File.rm(path) end)
    {listen, path}
  end

  defp read_line(socket) do
    {:ok, line} = :gen_tcp.recv(socket, 0, 10_000)
    String.trim_trailing(line, "\n")
  end

  # The lines up to (and with) the first that starts with prefix
  defp read_until(socket, prefix, acc \\ []) do
    line = read_line(socket)
    if String.starts_with?(line, prefix), do: Enum.reverse([line | acc]), else: read_until(socket, prefix, [line | acc])
  end

  defp end_group(os_pid), do: Processes.kill(["-#{os_pid}", "#{os_pid}"])

  defp await(check, what, tries \\ 500) do
    cond do
      check.() -> :ok
      tries == 0 -> flunk("no #{what} within 10 s")
      true -> Process.sleep(20) == :ok and await(check, what, tries - 1)
    end
  end

  defp kill_zygote(zygote) do
    old = Zygote.os_pid(zygote)
    # By the shell's kill: the image has no kill program
    :ok = Processes.kill([Integer.to_string(old)])
    await(fn -> Zygote.os_pid(zygote) not in [nil, old] and Zygote.ready?(zygote) end, "new zygote")
  end

  defp server(dir, zygote, room) do
    data = Path.join(dir, "session")
    File.mkdir_p!(data)
    File.touch!(Path.join(data, "AP_1.zip"))
    launch = fn seed -> {:ok, %Launch{argv: [Path.basename(seed)], first_lines: [room], room_password: room}} end

    {:ok, server} =
      GameServer.start_link(
        data_dir: data,
        launch: launch,
        spawner: {:zygote, zygote},
        user: nil,
        seed_poll: 50,
        backoff: 50,
        max_backoff: 200,
        stop_timeout: 2_000
      )

    server
  end

  defp texts(server), do: Enum.map(GameServer.log(server, 0).lines, & &1.text)

  defp await_status(server, status) do
    await(fn -> GameServer.state(server).status == status end, "status #{status}: #{inspect(texts(server))}")
  end

  defp await_line(server, text) do
    await(fn -> Enum.any?(texts(server), &String.contains?(&1, text)) end, "a line with #{inspect(text)}")
  end

  test "a game server is forked onto its socket with its environment alone, and its end is said", %{zygote: zygote} do
    System.put_env("RANDOGEDDON_TEST_SECRET", "not-for-game-servers")

    try do
      {listen, path} = listen()
      request = %{argv: ["AP_1.zip", "--port", "38282"], env: %{"AP_POINT_HINTS" => "false"}, socket: path}
      assert {:ok, os_pid} = Zygote.spawn(zygote, request)
      on_exit(fn -> end_group(os_pid) end)
      {:ok, socket} = :gen_tcp.accept(listen, 10_000)
      :ok = :gen_tcp.send(socket, "room-1\n")
      lines = read_until(socket, "server listening")

      assert "serving AP_1.zip --port 38282" in lines
      assert "hints false" in lines
      # Nothing of the gateway's environment but what is kept
      assert "secret -" in lines
      # In a session of its own (the gateway ends it by its group), its out-of-memory score raised
      assert "own session True" in lines
      assert Enum.any?(lines, &(&1 =~ ~r/^oom \d+$/ and oom(&1) >= ProcessUser.oom_game_server())), inspect(lines)
      # What the zygote imported is frozen: its pages stay shared
      assert Enum.any?(lines, &(&1 =~ ~r/^frozen [1-9]/)), inspect(lines)

      :ok = :gen_tcp.send(socket, "crash\n")
      assert_receive {:zygote_exit, ^zygote, ^os_pid, 3}, 10_000
    after
      System.delete_env("RANDOGEDDON_TEST_SECRET")
    end
  end

  test "a request it can't serve is refused, one that can't connect ends", %{zygote: zygote} do
    assert {:error, {:refused, _why}} = Zygote.spawn(zygote, %{argv: ["AP_1.zip", 7], socket: "/nowhere"})
    nowhere = Path.join(System.tmp_dir!(), "rg-zygote-test-nobody-#{System.unique_integer([:positive])}")
    assert {:ok, os_pid} = Zygote.spawn(zygote, %{argv: [], socket: nowhere})
    assert_receive {:zygote_exit, ^zygote, ^os_pid, 1}, 10_000
  end

  test "a zygote that crashed leaves its game servers running, and is started again", %{zygote: zygote} do
    {listen, path} = listen()
    assert {:ok, os_pid} = Zygote.spawn(zygote, %{argv: ["AP_1.zip"], socket: path})
    on_exit(fn -> end_group(os_pid) end)
    {:ok, socket} = :gen_tcp.accept(listen, 10_000)
    :ok = :gen_tcp.send(socket, "room-2\n")
    _ = read_until(socket, "server listening")

    kill_zygote(zygote)

    # Its game server runs on, on its own connection
    :ok = :gen_tcp.send(socket, "/players\n")
    assert List.last(read_until(socket, "console: ")) == "console: /players"
    # The new zygote forks as the old one did
    {listen2, path2} = listen()
    assert {:ok, other} = Zygote.spawn(zygote, %{argv: ["AP_2.zip"], socket: path2})
    on_exit(fn -> end_group(other) end)
    {:ok, socket2} = :gen_tcp.accept(listen2, 10_000)
    :ok = :gen_tcp.send(socket2, "room-3\n")
    assert "serving AP_2.zip" in read_until(socket2, "server listening")
    :ok = :gen_tcp.send(socket2, "/exit\n")
    assert_receive {:zygote_exit, ^zygote, ^other, 0}, 10_000

    # The first one's end isn't said (its zygote is gone): its connection closes
    :ok = :gen_tcp.send(socket, "/exit\n")
    assert read_until(socket, "saved") |> List.last() == "saved"
    assert :gen_tcp.recv(socket, 0, 10_000) == {:error, :closed}
    refute_receive {:zygote_exit, _zygote, ^os_pid, _status}, 200
  end

  describe "a game server forked by the zygote" do
    @describetag :shared_folder

    test "gets its room password first, its console, and its exit code from the zygote", %{
      dir: dir,
      zygote: zygote
    } do
      room = "r00m-5e1f0a"
      server = server(dir, zygote, room)
      assert GameServer.start(server) == :ok
      await_status(server, :running)
      assert GameServer.room_password(server) == room
      await_line(server, "a world prints")
      lines = texts(server)
      refute Enum.any?(lines, &String.contains?(&1, room)), inspect(lines)
      assert "a world prints ***" in lines
      assert Enum.any?(lines, &String.ends_with?(&1, "(Password: ***)")), inspect(lines)

      assert GameServer.command(server, "/players")
      await_line(server, "console: /players")
      assert GameServer.command(server, "/option password open")
      refute Enum.any?(texts(server), &(&1 =~ "console: /option"))

      # A crash: its exit code is the zygote's word, and it is started again
      assert GameServer.command(server, "crash")
      await_line(server, "exit code 3")
      await_status(server, :running)
      assert %{restarts: 1, last_exit_code: 3} = GameServer.state(server)

      # A stop: /exit on its console, it saves and ends
      assert GameServer.stop(server) == :ok
      assert GameServer.state(server).status == :stopped
      await_line(server, "saved")
      assert GameServer.room_password(server) == nil
      refute GameServer.command(server, "/players")
    end

    test "whose zygote ended: its end is its connection's close, its exit code unknown", %{dir: dir, zygote: zygote} do
      server = server(dir, zygote, "r00m-77aa")
      assert GameServer.start(server) == :ok
      await_status(server, :running)
      kill_zygote(zygote)

      assert GameServer.command(server, "crash")
      await_line(server, "an exit code that isn't known")
      # Started again by the new zygote
      await_status(server, :running)
      assert %{restarts: 1, last_exit_code: nil} = GameServer.state(server)
      assert GameServer.stop(server) == :ok
    end
  end

  defp oom("oom " <> score), do: String.to_integer(score)
end
