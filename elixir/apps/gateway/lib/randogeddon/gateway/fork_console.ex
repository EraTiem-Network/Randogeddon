defmodule Randogeddon.Gateway.ForkConsole do
  @moduledoc """
  The Unix socket a zygote's fork (`Randogeddon.Gateway.Zygote`) connects to and takes as its standard input, output
  and errors: here for a logic run (`Randogeddon.Gateway.Logic.Run`), made as `Randogeddon.Gateway.GameServer` makes
  its console's (which keeps its own copy of this, unchanged since 0.26.4).

  A directory of its own is made under `parent` with `mkdir`, which fails rather than use one that is there (another
  user's, or a link), named at random. Only its owner (the gateway) and, where there is a `user` (Archipelago's), that
  user's group get in: the directory `0710` and the socket `0660`, in that group (the gateway is one of it); without a
  user `0700` and `0600`. Being in that group isn't enough either: a connection is taken only from the process the
  zygote forked for it (`accept/4`), by its pid as the kernel recorded it at `connect()` (`SO_PEERCRED`), so another
  of that user's processes (an APWorld's code in a generation) can't take its place. Once connected, the socket and
  its directory are removed (`close/1`).
  """

  alias Randogeddon.Gateway.ProcessUser

  @enforce_keys [:dir, :path, :listen]
  defstruct [:dir, :path, :listen]

  @typedoc "A console waiting for its fork: its directory, its socket's path and the listening socket."
  @type t :: %__MODULE__{dir: Path.t(), path: Path.t(), listen: :gen_tcp.socket()}

  @doc "A new console under `parent` (`prefix` and a random part its directory's name), for `user`'s forks."
  @spec open(Path.t(), ProcessUser.t() | nil, String.t()) :: {:ok, t()} | {:error, term()}
  def open(parent, user, prefix) do
    case make_dir(parent, prefix, 5) do
      {:ok, dir} -> listen_in(dir, user)
      {:error, _} = error -> error
    end
  end

  defp make_dir(parent, prefix, tries) do
    dir = Path.join(parent, prefix <> Base.encode16(:crypto.strong_rand_bytes(8), case: :lower))

    case File.mkdir(dir) do
      :ok -> private_dir(dir)
      {:error, :eexist} when tries > 1 -> make_dir(parent, prefix, tries - 1)
      {:error, _} = error -> error
    end
  end

  defp private_dir(dir) do
    case File.chmod(dir, 0o700) do
      :ok ->
        {:ok, dir}

      {:error, _} = error ->
        _ = File.rmdir(dir)
        error
    end
  end

  defp listen_in(dir, user) do
    path = Path.join(dir, "console")
    opts = [:binary, active: false, packet: :raw, backlog: 8, ifaddr: {:local, path}]

    case :gen_tcp.listen(0, opts) do
      {:ok, listen} ->
        permitted(permit(dir, path, user), %__MODULE__{dir: dir, path: path, listen: listen})

      {:error, _} = error ->
        _ = File.rm_rf(dir)
        error
    end
  end

  defp permitted(:ok, console), do: {:ok, console}

  defp permitted(error, console) do
    _ = close(console)
    error
  end

  defp permit(_dir, path, nil), do: File.chmod(path, 0o600)

  defp permit(dir, path, %ProcessUser{group: group}) do
    with {:ok, gid} <- ProcessUser.gid(group),
         :ok <- File.chgrp(path, gid),
         :ok <- File.chmod(path, 0o660),
         :ok <- File.chgrp(dir, gid) do
      File.chmod(dir, 0o710)
    else
      :error -> {:error, {:unknown_group, group}}
      {:error, _} = error -> error
    end
  end

  @doc """
  The connection of the fork `os_pid` (by its pid alone), waited for until `deadline` (`System.monotonic_time/1` in
  ms). `exited?` is asked between the tries: once it says the fork ended, one more look for a connection it made
  before, then `{:error, :exited}`. The caller owns the connection (passive: `active: false`).
  """
  @spec accept(t(), pos_integer(), integer(), (-> boolean())) :: {:ok, :gen_tcp.socket()} | {:error, term()}
  def accept(%__MODULE__{listen: listen}, os_pid, deadline, exited?), do: accept_on(listen, os_pid, deadline, exited?)

  defp accept_on(listen, os_pid, deadline, exited?) do
    case :gen_tcp.accept(listen, 200) do
      {:ok, socket} -> take(socket, os_pid, fn -> accept_again(listen, os_pid, deadline, exited?) end)
      {:error, :timeout} -> accept_again(listen, os_pid, deadline, exited?)
      {:error, _} = error -> error
    end
  end

  defp accept_again(listen, os_pid, deadline, exited?) do
    cond do
      exited?.() -> last_look(listen, os_pid)
      System.monotonic_time(:millisecond) > deadline -> {:error, :timeout}
      true -> accept_on(listen, os_pid, deadline, exited?)
    end
  end

  defp last_look(listen, os_pid) do
    case :gen_tcp.accept(listen, 0) do
      {:ok, socket} -> take(socket, os_pid, fn -> last_look(listen, os_pid) end)
      {:error, _} -> {:error, :exited}
    end
  end

  defp take(socket, os_pid, otherwise) do
    if peer_pid(socket) == os_pid do
      {:ok, socket}
    else
      _ = :gen_tcp.close(socket)
      otherwise.()
    end
  end

  # SO_PEERCRED (SOL_SOCKET 1, option 17 on Linux): struct ucred {pid, uid, gid}, as the peer was at connect()
  defp peer_pid(socket) do
    case :inet.getopts(socket, [{:raw, 1, 17, 12}]) do
      {:ok, [{:raw, 1, 17, <<pid::native-signed-integer-size(32), _rest::binary>>}]} -> pid
      _ -> nil
    end
  end

  @doc "The console closed: nobody connects any more, its socket and directory are gone."
  @spec close(t() | nil) :: :ok
  def close(nil), do: :ok

  def close(%__MODULE__{listen: listen, dir: dir}) do
    _ = :gen_tcp.close(listen)
    _ = File.rm_rf(dir)
    :ok
  end
end
