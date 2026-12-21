defmodule Randogeddon.Gateway.ProcessesTest do
  # Archipelago's processes started as the gateway's own user (the switch to theirs needs the image): their
  # environment, their input, their output's lines, their end and their tree's (ProcessUserTest.kt and the process
  # parts of Archipelago.kt). Not async: a test puts a secret into the gateway's environment
  use ExUnit.Case, async: false

  alias Randogeddon.Gateway.Processes
  alias Randogeddon.Gateway.ProcessUser

  # command run to its end in a process of its own (the port's owner), within 10 s: its lines and its exit status
  defp run(command, opts \\ []) do
    task =
      Task.async(fn ->
        {:ok, proc} = Processes.start(command, nil, Keyword.put_new(opts, :user, nil))
        parent = self()
        status = Processes.each_line(proc, &send(parent, {:line, &1}))
        {lines([]), status}
      end)

    Task.await(task, 10_000)
  end

  defp lines(acc) do
    receive do
      {:line, line} -> lines([line | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  # Whether process os_pid has ended within about 5 s (gone, or a zombie its new parent hasn't collected yet)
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

  test "the environment: nothing of the gateway's but what is kept, Python's own, extra last" do
    gateway = %{"PATH" => "/usr/bin", "Home" => "/root", "DB_PASSWORD" => "x", "PYTHONNOUSERSITE" => "0"}
    user = ProcessUser.new("archipelago")
    env = Map.new(Processes.environment(gateway, user: user, worlds: true, extra: %{"AP_PORT" => "1"}))

    assert env[~c"DB_PASSWORD"] == false
    # Kept by name: never unset, so as the gateway has them. On Linux by the name as written (`Home` isn't `HOME`, so
    # it goes); on Windows in capitals, as Kotlin keeps them
    refute Map.has_key?(env, ~c"PATH")

    case :os.type() do
      {:win32, _} -> refute Map.has_key?(env, ~c"Home")
      _unix -> assert env[~c"Home"] == false
    end

    assert env[~c"HOME"] == ~c"/home/archipelago"
    assert env[~c"PYTHONSAFEPATH"] == ~c"1"
    assert env[~c"PYTHONNOUSERSITE"] == ~c"1"
    assert env[~c"PYTHONDONTWRITEBYTECODE"] == ~c"1"
    assert env[~c"PYTHONHASHSEED"] == ~c"0"
    assert env[~c"AP_PORT"] == ~c"1"

    # As the gateway's user: its home, no safe path; a game server: no fixed hash seed
    plain = Map.new(Processes.environment(gateway, []))
    refute Map.has_key?(plain, ~c"HOME") or Map.has_key?(plain, ~c"PYTHONSAFEPATH")
    refute Map.has_key?(plain, ~c"PYTHONHASHSEED")
  end

  @tag :linux
  test "Python reads no user site and writes no byte code, a seed's worlds are built with one hash seed, no secret" do
    System.put_env("RANDOGEDDON_TEST_SECRET", "not-for-processes")

    try do
      {plain, 0} = run(["sh", "-c", "env"])
      assert "PYTHONNOUSERSITE=1" in plain and "PYTHONDONTWRITEBYTECODE=1" in plain, inspect(plain)
      refute Enum.any?(plain, &String.starts_with?(&1, "PYTHONHASHSEED=")), inspect(plain)
      refute Enum.any?(plain, &String.contains?(&1, "RANDOGEDDON_TEST_SECRET")), inspect(plain)
      assert Enum.any?(plain, &String.starts_with?(&1, "PATH="))

      {worlds, 0} = run(["sh", "-c", "env"], worlds: true, extra: %{"AP_PORT" => "38282"})
      assert "PYTHONHASHSEED=#{Processes.worlds_hash_seed()}" in worlds
      assert "AP_PORT=38282" in worlds
    after
      System.delete_env("RANDOGEDDON_TEST_SECRET")
    end
  end

  @tag :linux
  test "its input is closed unless asked for: a read ends at once" do
    assert run(["sh", "-c", "cat; echo done"]) == {["done"], 0}
    assert run(["sh", "-c", "read line || echo ended"]) == {["ended"], 0}
  end

  @tag :linux
  test "as the gateway's user its out-of-memory score is raised by the gateway, its input open when asked" do
    {:ok, proc} = Processes.start(["sh", "-c", "read _; cat /proc/$$/oom_score_adj"], nil, input: true, user: nil)
    assert Processes.send_input(proc, "go\n") == :ok
    parent = self()
    assert Processes.each_line(proc, &send(parent, {:line, &1})) == 0
    assert lines([]) == [Integer.to_string(ProcessUser.oom_first())]
  end

  @tag :linux
  test "its lines are cut as they are read, its exit status is its own, in its own directory" do
    long = ~S(head -c 5000 /dev/zero | tr '\000' a; echo; echo short)
    assert run(["sh", "-c", long]) == {[String.duplicate("a", Processes.max_log_line()), "short"], 0}
    assert run(["sh", "-c", "echo out; echo err >&2; exit 3"]) == {["out", "err"], 3}

    task =
      Task.async(fn ->
        {:ok, proc} = Processes.start(["pwd"], "/", user: nil)
        parent = self()
        {Processes.each_line(proc, &send(parent, {:line, &1})), lines([])}
      end)

    assert Task.await(task) == {0, ["/"]}
  end

  @tag :linux
  test "a tree is ended: the process and what it started" do
    {:ok, proc} = Processes.start(["sh", "-c", "sleep 300 & echo $!; wait"], nil, user: nil)
    port = proc.port
    assert_receive {^port, {:data, data}}, 5_000
    child = data |> String.trim() |> String.to_integer()
    assert child in Processes.descendants(proc.os_pid)

    assert Processes.end_tree(proc) == :ok
    assert_receive {^port, {:exit_status, 137}}, 5_000
    assert ended_soon?(proc.os_pid)
    assert ended_soon?(child)
    # Ended already: nothing to do
    assert Processes.end_tree(proc) == :ok
  end

  @tag :linux
  test "a process whose owner ended is ended with its tree, none left an orphan" do
    parent = self()

    owner =
      spawn(fn ->
        {:ok, proc} = Processes.start(["sh", "-c", "sleep 300 & echo $!; wait"], nil, user: nil)
        port = proc.port

        receive do
          {^port, {:data, data}} -> send(parent, {:started, proc.os_pid, data |> String.trim() |> String.to_integer()})
        end

        Process.sleep(:infinity)
      end)

    assert_receive {:started, os_pid, child}, 5_000
    Process.exit(owner, :kill)
    assert ended_soon?(os_pid)
    assert ended_soon?(child)
  end

  test "a zygote's fork gets the environment as a whole: what is kept, Python's own, extra last" do
    gateway = %{"PATH" => "/usr/bin", "Home" => "/root", "DB_PASSWORD" => "x", "PYTHONNOUSERSITE" => "0"}
    user = ProcessUser.new("archipelago")
    env = Processes.child_environment(gateway, user: user, extra: %{"AP_POINT_HINTS" => "false"})

    assert env == %{
             "PATH" => "/usr/bin",
             "HOME" => "/home/archipelago",
             "PYTHONSAFEPATH" => "1",
             "PYTHONNOUSERSITE" => "1",
             "PYTHONDONTWRITEBYTECODE" => "1",
             "AP_POINT_HINTS" => "false"
           }
  end

  @tag :linux
  test "keep_sessions: a tree's end leaves a descendant in a session of its own" do
    # A zygote's game server: its own session (setsid), here started by the shell in the background. It says its
    # own pid: setsid forks when it is its group's leader already, then `$!` would be the setsid that waits (-w).
    # Then it lets go of the port's output, as a game server does (its socket on 0, 1, 2): while a process holds the
    # port's pipe, the port sees no end and reports no exit status
    own_session = ~S(setsid -w sh -c 'echo "own $$"; exec sleep 300 </dev/null >/dev/null 2>&1' &)
    script = own_session <> ~S( sleep 300 & echo "same $!"; wait)
    {:ok, proc} = Processes.start(["sh", "-c", script], nil, user: nil, keep_sessions: true)
    port = proc.port
    %{"own" => own, "same" => same} = tagged_pids(port, "")

    assert Processes.end_tree(proc.os_pid, Processes.start_time(proc.os_pid), keep_sessions: true) == :ok
    assert_receive {^port, {:exit_status, 137}}, 5_000
    assert ended_soon?(same)
    refute ended_soon?(own, 10)
    Processes.kill([Integer.to_string(own)])
    assert ended_soon?(own)
  end

  @tag :linux
  test "a guard ends a tree its owner didn't start as a port when the owner ends, and not after :done" do
    {:ok, proc} = Processes.start(["sh", "-c", "sleep 300 & echo $!; wait"], nil, user: nil)
    port = proc.port
    assert_receive {^port, {:data, _child}}, 5_000
    started = Processes.start_time(proc.os_pid)
    owner = spawn(fn -> Process.sleep(:infinity) end)

    done = Processes.guard(owner, proc.os_pid, started)
    send(done, :done)
    Process.exit(owner, :kill)
    refute ended_soon?(proc.os_pid, 10)

    other = spawn(fn -> Process.sleep(:infinity) end)
    _guard = Processes.guard(other, proc.os_pid, started)
    Process.exit(other, :kill)
    assert_receive {^port, {:exit_status, 137}}, 5_000
  end

  # The pids port's output names, a line `<tag> <pid>` each, once there are two (in either order)
  defp tagged_pids(port, text) do
    pids =
      for line <- String.split(text, "\n"), [tag, pid] <- [String.split(line)], into: %{} do
        {tag, String.to_integer(pid)}
      end

    if map_size(pids) == 2 and String.ends_with?(text, "\n") do
      pids
    else
      receive do
        {^port, {:data, data}} -> tagged_pids(port, text <> data)
      after
        5_000 -> flunk("no pids in #{inspect(text)}")
      end
    end
  end

  @tag :linux
  test "one that ends by itself leaves its owner and nothing else" do
    {:ok, proc} = Processes.start(["sh", "-c", "exit 0"], nil, user: nil)
    port = proc.port
    assert_receive {^port, {:exit_status, 0}}, 5_000
    assert Processes.end_tree(proc) == :ok
  end
end
