defmodule Randogeddon.Gateway.ProcessUser do
  @moduledoc """
  The user Archipelago's processes run as (MultiServer, Generate.py, the logic and spoiler runs, the small scripts: all
  of them run APWorld code, which is third-party), `name`, with a group of the same name the gateway is a member of
  (the Kotlin gateway's ProcessUser.kt). In the gateway's image its start (`gateway/docker-entrypoint.sh`) gives the
  gateway its own user with only `CAP_SETUID`, `CAP_SETGID` and `CAP_KILL` and names this one (`AP_RUN_AS`); each
  process then starts through `setpriv` as this user, every capability dropped (`command/4`). Another user can't read
  the gateway's environment (the database login, the internal token), its memory or its open files, nor what the data
  directory keeps for the gateway alone (`prepare/2`); the gateway still ends and pauses its processes (`CAP_KILL`).
  Without a name (the tests, a gateway started as any other user) they run as the gateway.

  The group is a name, or a number (a gid: the tests stand their own group in for the processes' one). A name is
  looked up in `/etc/group`, the image's only source of groups.

  Modes and groups are changed through `Randogeddon.Gateway.SharedFolder.give/4`: on the file opened without following
  a link (`fchmod`, `fchown`), as Kotlin's `NOFOLLOW_LINKS` changes them. Erlang's `File.chmod/2` would follow one.
  """

  import Bitwise

  require Logger

  alias Randogeddon.Gateway.SharedFolder

  # How readily the kernel ends one of Archipelago's processes when the gateway's container is out of memory
  # (oom_score_adj): a generation, a spoiler log's run, a logic and the short scripts first, a game server after them
  # (it is taken first only if it holds a fifth of the container's memory more than the largest of those), the gateway
  # (0) and every session with it last
  @oom_first 1000
  @oom_game_server 800
  # How many processes and threads Archipelago's user may have at once, all of its processes together: fewer than the
  # container's pids_limit (4096), so a fork loop in an APWorld's code leaves the gateway its threads
  @processes 3072
  # The largest file one of Archipelago's processes may write (bytes; more ends it): an uploaded seed may unpack to
  # 512 MB, and no full disk from one file
  @file_size 4 * 1024 * 1024 * 1024

  # The data directory itself: Archipelago's group only passes through it (to sessions/), nobody else gets in
  @pass_only 0o710
  # sessions/, the parent of the processes' temporary directories: passed through, not listed; what is made in it is
  # the group's
  @pass_shared 0o2710
  # A directory the processes read and write (a session's, a temporary one); what is made in it is the group's
  @shared_dir 0o2770
  @shared_file 0o660
  # A directory and a file the processes only read (the uploaded seeds, custom_worlds/)
  @read_dir 0o2750
  @read_file 0o640
  # Everything but the owner's and the group's bits (setgid, sticky, the others')
  @others 0o7007

  @enforce_keys [:name, :group]
  defstruct [:name, :group]

  @type t :: %__MODULE__{name: String.t(), group: String.t() | non_neg_integer()}

  @doc "The out-of-memory score of a generation, a logic, a spoiler log's run and the short scripts: ended first."
  @spec oom_first() :: 1000
  def oom_first, do: @oom_first

  @doc "The out-of-memory score of a game server: ended after the others."
  @spec oom_game_server() :: 800
  def oom_game_server, do: @oom_game_server

  @doc "How many processes and threads Archipelago's user may have at once."
  @spec processes() :: pos_integer()
  def processes, do: @processes

  @doc "The largest file one of Archipelago's processes may write (bytes)."
  @spec file_size() :: pos_integer()
  def file_size, do: @file_size

  @doc "The user `name`, in group `group` (the user's own name where none is given)."
  @spec new(String.t(), String.t() | non_neg_integer() | nil) :: t()
  def new(name, group \\ nil), do: %__MODULE__{name: name, group: group || name}

  @doc "The processes' own user from the setting (`AP_RUN_AS`, set by the image's start); `nil` when it is empty."
  @spec from(String.t()) :: t() | nil
  def from(setting) do
    case String.trim(setting) do
      "" -> nil
      name -> new(name)
    end
  end

  @doc "Its home directory (`useradd --create-home`): where Archipelago keeps what it writes outside its own directory."
  @spec home(t()) :: String.t()
  def home(%__MODULE__{name: name}), do: "/home/#{name}"

  @doc """
  `command` as this user: `setpriv` switches to it with no other group and no capability left to keep or pass on (none
  inheritable, none ambient, no new ones through an executable: `no_new_privs`), `prlimit` bounds what it may take
  (`processes/0` of this user's at once, `file_size/0` a file, and `memory` bytes of address space where given;
  lowering needs no privilege, and they stay through the exec), then `choom` raises its out-of-memory score to
  `oom_score` (raising needs no privilege either). None takes an option from `command`: it follows `--`.
  """
  @spec command(t(), [String.t()], integer(), pos_integer() | nil) :: [String.t()]
  def command(%__MODULE__{} = user, command, oom_score, memory \\ nil) do
    memory_limit = if memory, do: ["--as=#{memory}"], else: []

    ["setpriv", "--reuid=#{user.name}", "--regid=#{user.group}", "--clear-groups", "--inh-caps=-all"] ++
      ["--ambient-caps=-all", "--no-new-privs", "--", "prlimit", "--nproc=#{@processes}", "--fsize=#{@file_size}"] ++
      memory_limit ++ ["--", "choom", "-n", Integer.to_string(oom_score), "--"] ++ command
  end

  @doc """
  `path` in the processes' group with `mode` (setgid included), only where it isn't so already; `false`: it can't be
  (not the gateway's own, or gone, or the group unknown). A symbolic link is left as it is, and so is anything but a
  file or a directory (a FIFO the processes made).
  """
  @spec give(t(), Path.t(), non_neg_integer()) :: boolean()
  def give(%__MODULE__{} = user, path, mode) do
    case gid(user.group) do
      {:ok, gid} -> give_gid(gid, path, mode)
      :error -> false
    end
  end

  @doc "A directory the processes read and write (a session's, a temporary one)."
  @spec share(t(), Path.t()) :: boolean()
  def share(user, dir), do: give(user, dir, @shared_dir)

  @doc "A directory the processes only pass through, to what is shared in it (the temporary directories' parent)."
  @spec pass_through(t(), Path.t()) :: boolean()
  def pass_through(user, dir), do: give(user, dir, @pass_shared)

  @doc "A file (or a directory) the processes only read: an uploaded seed, an APWorld in `custom_worlds/`."
  @spec readable(t(), Path.t()) :: boolean()
  def readable(user, path), do: give(user, path, if(File.dir?(path), do: @read_dir, else: @read_file))

  @doc """
  The data directory as the processes may reach it, at every start of the gateway (the first after an update too, over
  what a gateway before it made as its own): `sessions/<id>/` read and written (the seed, the save, the YAMLs of its
  generation, its room), `seed-uploads/` read; nothing else of it (the APWorld library, `old/`, `minecraft/`), which
  only the gateway (and the tracker, the same user) reaches. What can't be changed (another user's) is said once.
  """
  @spec prepare(t(), Path.t()) :: :ok
  def prepare(%__MODULE__{} = user, data_dir) do
    _ = File.mkdir_p(Path.join(data_dir, "sessions"))
    _ = File.mkdir_p(Path.join(data_dir, "seed-uploads"))

    case gid(user.group) do
      {:ok, gid} ->
        own = {data_dir, give_gid(gid, data_dir, @pass_only)}
        results = [own | Enum.flat_map(entries(data_dir), &prepare_entry(gid, &1))]
        refused = for {path, false} <- results, do: path
        warn_refused(user, refused)

      :error ->
        Logger.warning("Archipelago's group #{user.group} is unknown: the data directory is left as it is")
    end

    :ok
  end

  defp prepare_entry(gid, entry) do
    case Path.basename(entry) do
      "sessions" ->
        # Each session's whole directory: what a gateway before this one made is its own group's, not the processes'
        sessions = for dir <- entries(entry), File.dir?(dir), result <- walk(gid, dir), do: result
        [{entry, give_gid(gid, entry, @pass_shared)} | sessions]

      "seed-uploads" ->
        [{entry, give_gid(gid, entry, @read_dir)} | Enum.map(entries(entry), &{&1, give_gid(gid, &1, @read_file)})]

      _other ->
        [{entry, close(gid, entry)}]
    end
  end

  # path and everything below it (links not followed): folders read and written, files too
  defp walk(gid, path) do
    case File.lstat(path) do
      {:ok, %File.Stat{type: :directory}} ->
        own = {path, give_gid(gid, path, @shared_dir)}

        case File.ls(path) do
          {:ok, names} -> [own | Enum.flat_map(names, &walk(gid, Path.join(path, &1)))]
          {:error, _} -> [own, {path, false}]
        end

      {:ok, _other} ->
        [{path, give_gid(gid, path, @shared_file)}]

      {:error, _} ->
        [{path, false}]
    end
  end

  defp warn_refused(_user, []), do: :ok

  defp warn_refused(user, [first | _] = refused) do
    Logger.warning(
      "#{length(refused)} of the data directory's entries couldn't be given to Archipelago's user #{user.name} or " <>
        "closed to it (not the gateway's own, e.g. #{first}): on the host they must belong to uid 1000, as the rest"
    )
  end

  defp give_gid(gid, path, mode) do
    path = Path.expand(path)
    SharedFolder.give(Path.dirname(path), Path.basename(path), gid, mode) == :ok
  end

  # path closed to the processes: nobody else's bits, nor the group's where the group is theirs
  defp close(gid, path) do
    path = Path.expand(path)
    {root, name} = {Path.dirname(path), Path.basename(path)}

    case SharedFolder.stat(root, name) do
      {:ok, %{type: type, mode: mode} = attributes} when type in [:regular, :directory] ->
        kept = if attributes.gid == gid, do: 0o700, else: 0o770
        closed = mode &&& bnot(@others) &&& kept
        closed == mode or SharedFolder.give(root, name, nil, closed) == :ok

      {:ok, _other} ->
        true

      {:error, _} ->
        false
    end
  end

  defp entries(dir) do
    case File.ls(dir) do
      {:ok, names} -> Enum.map(names, &Path.join(dir, &1))
      {:error, _} -> []
    end
  end

  @doc "The group's number: a number as it is, a name from `/etc/group`; `:error` where there is none of that name."
  @spec gid(String.t() | non_neg_integer()) :: {:ok, non_neg_integer()} | :error
  def gid(group) when is_integer(group) and group >= 0, do: {:ok, group}

  def gid(group) when is_binary(group) do
    with {:ok, text} <- File.read("/etc/group"),
         [_name, _password, gid | _members] <- group_line(text, group),
         {number, ""} when number >= 0 <- Integer.parse(gid) do
      {:ok, number}
    else
      _ -> :error
    end
  end

  defp group_line(text, group) do
    text
    |> String.split("\n")
    |> Enum.map(&String.split(&1, ":"))
    |> Enum.find(&match?([^group | _], &1))
  end

  @doc "`path`'s mode bits (setgid, sticky and the permissions), not following a link."
  @spec mode_of(Path.t()) :: non_neg_integer()
  def mode_of(path) do
    %File.Stat{mode: mode} = File.lstat!(path)
    mode &&& 0o7777
  end
end
