defmodule Randogeddon.Gateway.Processes do
  @moduledoc """
  Archipelago's processes (Archipelago.kt's `startProcess`, `withoutSecrets`, `raiseOomScore`, `endTree`,
  `eachLine`): started as an Erlang Port (`:spawn_executable`, the output a binary stream with the errors in it, the
  exit status at the end) by the process that calls `start/3`, which gets the output's messages and owns the port.

  **The environment.** Archipelago's Python gets nothing of the gateway's environment (the database login, the internal
  token) but `kept/0`. A Port's `:env` only adds or unsets variables of the gateway's own environment, so every one not
  kept is unset (`{name, false}`), then the Python ones are added as Kotlin adds them. That alone doesn't keep the
  secrets from it: a process of the gateway's user could read them in `/proc/<gateway>/environ`; in the image it runs as
  a user of its own (`Randogeddon.Gateway.ProcessUser`), which can't.

  **Its own session.** Erlang starts each port program in a session and process group of its own: OTP's
  `erl_child_setup` calls `setsid()` in the child it forks, before the exec. So the Port's OS pid is the process, the
  leader of its session and its process group's ID; `setpriv`, `prlimit`, `choom` and `sh` exec in place. No `setsid`
  program is put before it: as a group leader already it couldn't call `setsid()` in place and would fork, leaving the
  port its own parent's exit status (0 at once) and the process a child the port no longer sees. Its standard input is
  closed unless `input: true`: a Port can't close its input alone (closing the port closes the output too), so the
  process starts as `sh -c 'exec "$@" </dev/null' sh <command>`, which gives it `/dev/null`: it reads its end at once
  (after an error Generate.py waits for Enter, an atexit `input()`, which the end makes an end), and the exec leaves no
  shell between.

  **Ending a tree** (`end_tree/1`): Kotlin ends the process and every descendant. Here the descendants are looked up in
  `/proc` (as Java's `ProcessHandle.descendants` does), then the process, each descendant and the whole process group
  (`-<pgid>`, which also reaches a descendant whose parent ended before) get SIGKILL (`kill`, the shell's, as Kotlin's
  pausing sends its signals; the gateway holds `CAP_KILL` for Archipelago's user), the process first, so its port sees
  the kill (137). Each target is signalled on its own: one gone already (a group none is left of) stops none of the
  others. A descendant that made a session of its own and whose parent ended is out of reach, as in Kotlin.

  **No orphans.** A Port only closes the program's pipes when its owner ends, and a program that doesn't read its
  input runs on. So each start also spawns a watcher, which monitors the owner and the port: the owner's end (or the
  port's while the owner is gone) ends the tree; the port's end while the owner lives ends the watcher alone (the
  process ended, or the owner closed it). The watcher signals the pid only while it is still the process started (its
  start time in `/proc` as at the start) or gone (its number then stays its process group's while any of the group is
  left), never a later process given the same pid. A gateway killed as a whole (its VM gone) leaves them to the
  container's end.
  """

  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.ProcessUser

  # What Archipelago's processes keep of the gateway's environment: what Python and the release need, nothing else
  # (the last ones are what a process needs on Windows, where Kotlin's tests run)
  @kept ~w(PATH HOME LANG LC_ALL TZ TMPDIR PYTHONUNBUFFERED SKIP_REQUIREMENTS_UPDATE AP_HOME SYSTEMROOT PATHEXT COMSPEC
           TEMP TMP)
  # How long a line of a process's output is kept at most: a longer one is cut as it is read, before its passwords are
  # masked
  @max_log_line 2000
  # The hash seed of every run that builds a seed's worlds (the generation, the spoiler log's later levels, the logic):
  # Python's string hashes, and with them the order of a set of names, are the same in each. Not for the game servers,
  # whose dictionaries hold what clients send
  @worlds_hash_seed "0"

  @enforce_keys [:port, :os_pid]
  defstruct [:port, :os_pid]

  @typedoc "A started process: its port (owned by the process that started it) and its OS pid (`nil`: ended at once)."
  @type t :: %__MODULE__{port: port(), os_pid: pos_integer() | nil}

  @typedoc """
  `start/3`'s options: `extra` variables added, `input` kept open, the `oom_score` (`ProcessUser.oom_first/0` by
  default), the `user` (default: the application's `:process_user`, set at the start; `nil`: the gateway's own),
  `worlds` (it builds a seed's worlds: `worlds_hash_seed/0`), `memory` (its address space's bound in bytes, as its own
  user only).
  """
  @type option ::
          {:extra, %{optional(String.t()) => String.t()}}
          | {:input, boolean()}
          | {:oom_score, integer()}
          | {:user, ProcessUser.t() | nil}
          | {:worlds, boolean()}
          | {:memory, pos_integer() | nil}

  @doc "The variables of the gateway's environment its processes keep (by their names in capitals)."
  @spec kept() :: [String.t()]
  def kept, do: @kept

  @doc "How long a line of a process's output is kept at most (characters)."
  @spec max_log_line() :: pos_integer()
  def max_log_line, do: @max_log_line

  @doc "Python's hash seed for every run that builds a seed's worlds."
  @spec worlds_hash_seed() :: String.t()
  def worlds_hash_seed, do: @worlds_hash_seed

  @doc """
  The Port's `:env` for a process, from the gateway's environment `gateway_env`: each variable not in `kept/0` unset;
  then, as its own user, `HOME` its home and `PYTHONSAFEPATH` (its script's directory not first on its path);
  `PYTHONNOUSERSITE` and `PYTHONDONTWRITEBYTECODE` always; `PYTHONHASHSEED` for `worlds`; `extra` last, over them.
  """
  @spec environment(%{optional(String.t()) => String.t()}, [option()]) :: [{charlist(), charlist() | false}]
  def environment(gateway_env, opts) do
    removed = for {name, _value} <- gateway_env, String.upcase(name) not in @kept, into: %{}, do: {name, false}
    user = Keyword.get(opts, :user)
    own = if user, do: %{"HOME" => ProcessUser.home(user), "PYTHONSAFEPATH" => "1"}, else: %{}
    python = %{"PYTHONNOUSERSITE" => "1", "PYTHONDONTWRITEBYTECODE" => "1"}
    worlds = if Keyword.get(opts, :worlds, false), do: %{"PYTHONHASHSEED" => @worlds_hash_seed}, else: %{}

    [own, python, worlds, Keyword.get(opts, :extra, %{})]
    |> Enum.reduce(removed, &Map.merge(&2, &1))
    |> Enum.map(fn {name, value} -> {String.to_charlist(name), env_value(value)} end)
  end

  defp env_value(false), do: false
  defp env_value(value), do: String.to_charlist(value)

  @doc """
  Starts one of Archipelago's processes: `command` in `home` (`nil`: the gateway's directory), without the gateway's
  secrets (`environment/2`), its errors in its output, in a session of its own, as its user (`option/0`). Its standard
  input is closed unless `input: true`. Its out-of-memory score is raised to `oom_score`: when the container's memory
  is full, the kernel ends it before the gateway, which then sees it end as any other end. As its own user it raises
  its score itself (`choom`): the gateway may not write another user's; else the gateway raises it right after the
  start. The caller owns the port: it gets `{port, {:data, binary}}` and `{port, {:exit_status, status}}`
  (`each_line/3` reads them), and its end ends the process's tree.
  """
  @spec start([String.t(), ...], Path.t() | nil, [option()]) :: {:ok, t()} | {:error, term()}
  def start([_ | _] = command, home, opts \\ []) do
    user = Keyword.get_lazy(opts, :user, fn -> Application.get_env(:gateway, :process_user) end)
    oom_score = Keyword.get(opts, :oom_score, ProcessUser.oom_first())
    full = if user, do: ProcessUser.command(user, command, oom_score, Keyword.get(opts, :memory)), else: command
    args = if Keyword.get(opts, :input, false), do: full, else: ["sh", "-c", ~s(exec "$@" </dev/null), "sh" | full]
    env = environment(System.get_env(), Keyword.put(opts, :user, user))

    [program | rest] = args

    case System.find_executable(program) do
      nil -> {:error, {:not_found, program}}
      executable -> open(executable, rest, home, env, if(user, do: nil, else: oom_score))
    end
  end

  defp open(executable, args, home, env, oom_score) do
    cd = if home, do: [cd: String.to_charlist(home)], else: []
    options = [:binary, :exit_status, :stderr_to_stdout, :use_stdio, :hide, args: args, env: env] ++ cd
    port = Port.open({:spawn_executable, executable}, options)

    os_pid =
      case Port.info(port, :os_pid) do
        {:os_pid, os_pid} -> os_pid
        nil -> nil
      end

    if os_pid do
      _ = oom_score && raise_oom_score(os_pid, oom_score)
      watch(self(), port, os_pid, start_time(os_pid))
    end

    {:ok, %__MODULE__{port: port, os_pid: os_pid}}
  rescue
    error in [ErlangError, ArgumentError] -> {:error, Exception.message(error)}
  end

  defp watch(owner, port, os_pid, started) do
    _ = spawn(fn -> reap(owner, port, os_pid, started) end)
    :ok
  end

  defp reap(owner, port, os_pid, started) do
    owner_ref = Process.monitor(owner)
    port_ref = Port.monitor(port)

    receive do
      {:DOWN, ^owner_ref, :process, _owner, _reason} ->
        end_own_tree(os_pid, started)

      {:DOWN, ^port_ref, :port, _port, _reason} ->
        if Process.alive?(owner), do: :ok, else: end_own_tree(os_pid, started)
    end
  end

  # The tree of os_pid, unless the pid is another process's by now (not the start time seen at the start). One gone
  # leaves its number to its process group while any of the group is left: that is still its tree's
  defp end_own_tree(os_pid, started) do
    case start_time(os_pid) do
      ^started -> end_tree(os_pid)
      nil -> end_tree(os_pid)
      _other -> :ok
    end
  end

  @doc "Writes `data` to the process's standard input (started with `input: true`); `{:error, :closed}` after its end."
  @spec send_input(t(), iodata()) :: :ok | {:error, :closed}
  def send_input(%__MODULE__{port: port}, data) do
    true = Port.command(port, data)
    :ok
  rescue
    ArgumentError -> {:error, :closed}
  end

  @doc """
  Hands the process's output to `on_line`, line by line, each cut to `max` characters as it is read
  (`Randogeddon.Gateway.LineReader`), until it ends; then its exit status (137 after a kill). Only its owner can.
  """
  @spec each_line(t(), (String.t() -> any()), non_neg_integer()) :: non_neg_integer()
  def each_line(%__MODULE__{port: port}, on_line, max \\ @max_log_line) do
    read_lines(port, LineReader.new(max), on_line)
  end

  defp read_lines(port, reader, on_line) do
    receive do
      {^port, {:data, data}} ->
        {lines, reader} = LineReader.feed(reader, data)
        Enum.each(lines, on_line)
        read_lines(port, reader, on_line)

      {^port, {:exit_status, status}} ->
        Enum.each(LineReader.finish(reader), on_line)
        status
    end
  end

  @doc """
  Ends the process and every process it started, and theirs (a world's own patcher): none of them runs on (see the
  module's doc). Also as Archipelago's own user: the gateway holds `CAP_KILL` there. A started process only while its
  port is open (after its end its pid may be another's); a pid as it is.
  """
  @spec end_tree(t() | pos_integer() | nil) :: :ok
  def end_tree(%__MODULE__{port: port, os_pid: os_pid}), do: if(Port.info(port), do: end_tree(os_pid), else: :ok)
  def end_tree(nil), do: :ok

  def end_tree(os_pid) when is_integer(os_pid) and os_pid > 1 do
    pid = Integer.to_string(os_pid)
    kill([pid, "-" <> pid | Enum.map(descendants(os_pid), &Integer.to_string/1)])
  end

  @doc """
  SIGKILL to each of `targets` (process IDs; `-<id>`: a process group) in their order, by one shell: each on its own,
  so one gone already stops none of the others.
  """
  @spec kill([String.t()]) :: :ok
  def kill([]), do: :ok

  def kill(targets) do
    script = ~s(for target in "$@"; do kill -s KILL -- "$target" 2>/dev/null; done; exit 0)
    _ = System.cmd("sh", ["-c", script, "sh" | targets])
    :ok
  rescue
    ErlangError -> :ok
  end

  @doc "The processes below `os_pid` (its children, theirs, ...), from `/proc`; none where there is no `/proc`."
  @spec descendants(pos_integer()) :: [pos_integer()]
  def descendants(os_pid) do
    children = children_by_parent()
    collect(Map.get(children, os_pid, []), children, [])
  end

  defp collect([], _children, acc), do: acc
  defp collect([pid | rest], children, acc), do: collect(Map.get(children, pid, []) ++ rest, children, [pid | acc])

  defp children_by_parent do
    case File.ls("/proc") do
      {:ok, names} ->
        names
        |> Enum.flat_map(&with_parent/1)
        |> Enum.reduce(%{}, fn {pid, parent}, acc -> Map.update(acc, parent, [pid], &[pid | &1]) end)

      {:error, _} ->
        %{}
    end
  end

  defp with_parent(name) do
    with {pid, ""} when pid > 0 <- Integer.parse(name),
         {:ok, parent} <- parent_of(pid) do
      [{pid, parent}]
    else
      _ -> []
    end
  end

  defp parent_of(pid) do
    case stat_field(pid, 1) do
      nil -> :error
      parent -> {:ok, parent}
    end
  end

  # When the process started (clock ticks after the boot), to tell it from a later one with its pid; nil: gone
  defp start_time(pid), do: stat_field(pid, 19)

  # A number of /proc/<pid>/stat after the command's name in parentheses (which may hold any character): 0 its state,
  # 1 its parent, 19 its start time (proc(5)'s fields 3, 4 and 22)
  defp stat_field(pid, index) do
    with {:ok, stat} <- File.read("/proc/#{pid}/stat"),
         field when is_binary(field) <- stat |> String.split(")") |> List.last() |> String.split() |> Enum.at(index),
         {number, ""} when number >= 0 <- Integer.parse(field) do
      number
    else
      _ -> nil
    end
  end

  @doc """
  Process `os_pid`'s out-of-memory score raised to `score` (a process may raise its own user's); nothing where there
  is no `/proc`.
  """
  @spec raise_oom_score(pos_integer(), integer()) :: :ok
  def raise_oom_score(os_pid, score) do
    path = "/proc/#{os_pid}/oom_score_adj"
    _ = File.exists?(path) and File.write(path, Integer.to_string(score))
    :ok
  end
end
