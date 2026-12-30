defmodule Randogeddon.Gateway.SharedFolder do
  @moduledoc """
  A folder Archipelago's user (`Randogeddon.Gateway.ProcessUser`) writes into too: a session's directory, a process's
  temporary one. That user runs third-party APWorld code, which can put a symbolic link (or a FIFO, a directory) where
  the gateway expects its file, and swap it between a look and a use; through a link the gateway, another user with
  other rights, would read what only it may (its own environment in `/proc/self/environ`) into a file that user reads or
  hands out, or write and delete where only the gateway may. So nothing here follows a link below the root: each folder
  is opened one name at a time, a file is read only when it is a regular one, written only as a new one (`<name>.new`,
  `O_EXCL`) that is then renamed over the old one at once, and a tree is deleted without entering a link (at most 64
  levels deep).

  Erlang's file API can't do that (it opens by path, following links), so the system calls are made by a small C
  program, `c_src/shared_folder.c`, built into the app's `priv/` (the gateway's Mix compiler `compile.shared_folder`,
  Linux only) and run as an Erlang Port, which this GenServer owns. The root of each call is trusted (a folder that user
  can't replace) and is opened without following a link only at its last part; names below it are relative, parts
  between `/` (empty parts are left out; `.` and `..` are refused: `:bad_name`).

  The protocol (documented in full at the top of the C file): `{:packet, 4}` frames, one request and one answer each,
  in order. A request is an operation's byte and its fields, big-endian, texts as a 16-bit length and their bytes; an
  answer is `0` and its result, or `1` and the reason (an errno's name as Erlang names it, e.g. `enoent`, `eloop`, or
  the helper's own: `not_regular`, `bad_name`, `bad_handle`, `too_many_handles`, `too_large`). Files are read and
  written in chunks of 256 KiB through handles the helper keeps open (128 at most): a seed of hundreds of MB is never
  whole in memory. A handle is closed when its owner (the process that opened it) ends.

  Each request waits at most a minute for its answer; then the helper is ended and started again at the next request.
  A helper that ended, or none built (no Linux, no compiler), is an `{:error, _}` for the caller, never its crash.
  Requests are served one at a time.
  """

  use GenServer

  require Logger

  alias Randogeddon.Gateway.Processes

  @op_stat 1
  @op_list 2
  @op_open_read 3
  @op_read 4
  @op_pread 5
  @op_close 6
  @op_open_write 7
  @op_write 8
  @op_commit 9
  @op_mkdir 10
  @op_move 11
  @op_delete 12
  @op_give 13

  # The most read or written in one request (the helper's CHUNK)
  @chunk 256 * 1024
  # The longest root or name the helper takes
  @max_path 4096
  @keep_group 0xFFFF_FFFF
  # How long one request may take before the helper is ended (a deep tree's deletion takes seconds)
  @request_timeout 60_000
  # How long a caller waits, its turn included: then it gets {:error, :timeout}
  @call_timeout 300_000

  @reasons ~w(enoent eloop enotdir eisdir eexist eacces eperm enospc efbig ebusy enotempty erofs exdev emfile
              enametoolong enfile eio einval edquot enomem eagain enxio etxtbsy not_regular bad_name bad_request
              bad_handle too_many_handles too_large)a
  @reason_names Map.new(@reasons, &{Atom.to_string(&1), &1})

  @typedoc "Why a call failed: an errno's name (`:enoent`, `:eloop`, ...), the helper's own, or the gateway's."
  @type reason :: atom() | String.t()

  @typedoc "A name's attributes, not following a link: `mtime` in nanoseconds since 1970, `mode` the bits of 0o7777."
  @type attributes :: %{
          type: :regular | :directory | :symlink | :other,
          size: non_neg_integer(),
          mtime: integer(),
          mode: non_neg_integer(),
          gid: non_neg_integer()
        }

  @typedoc "An open file: the helper's run (`epoch`) and its handle there."
  @type handle :: {:shared_folder, non_neg_integer(), non_neg_integer()}

  @typedoc "What `write/3`'s function writes with: each call one more piece (a failure ends the write)."
  @type writer :: (iodata() -> :ok)

  @doc "The GenServer owning the helper, under this module's name."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(_opts), do: GenServer.start_link(__MODULE__, :ok, name: __MODULE__)

  @doc "The helper's program in the app's `priv/`; `nil` where it isn't built."
  @spec helper() :: Path.t() | nil
  def helper do
    case :code.priv_dir(:gateway) do
      {:error, _} ->
        nil

      dir ->
        path = Path.join(to_string(dir), "shared_folder")
        if File.regular?(path), do: path
    end
  end

  @doc "How much is read or written in one request at most (bytes)."
  @spec chunk_size() :: pos_integer()
  def chunk_size, do: @chunk

  @doc """
  The regular file `name` under `root`, at most `max` bytes: `:too_large` for more, `:not_regular` for a link, a FIFO or
  a folder.
  """
  @spec read(Path.t(), String.t(), non_neg_integer()) :: {:ok, binary()} | {:error, reason()}
  def read(root, name, max) do
    with {:ok, data} <- reduce(root, name, max, [], fn data, acc -> [acc, data] end) do
      {:ok, IO.iodata_to_binary(data)}
    end
  end

  @doc "As `read/3`, as text: what isn't UTF-8 becomes U+FFFD."
  @spec read_text(Path.t(), String.t(), non_neg_integer()) :: {:ok, String.t()} | {:error, reason()}
  def read_text(root, name, max) do
    with {:ok, data} <- read(root, name, max) do
      {:ok, String.replace_invalid(data)}
    end
  end

  @doc """
  The regular file `name` handed to `fun` in pieces of at most 256 KiB, at most `max` bytes in all: more is
  `:too_large`, after the pieces before were handed on.
  """
  @spec copy_to(Path.t(), String.t(), (binary() -> any()), non_neg_integer()) :: :ok | {:error, reason()}
  def copy_to(root, name, fun, max) when is_function(fun, 1) do
    copy = fn data, acc ->
      _ = fun.(data)
      acc
    end

    case reduce(root, name, max, nil, copy) do
      {:ok, _acc} -> :ok
      {:error, _reason} = error -> error
    end
  end

  @doc """
  The regular file `name` read in pieces of at most 256 KiB into `acc` by `fun` (`fun.(piece, acc)`), at most `max`
  bytes in all (`:too_large`). What `read/3` and `copy_to/4` are made of.
  """
  @spec reduce(Path.t(), String.t(), non_neg_integer(), acc, (binary(), acc -> acc)) :: {:ok, acc} | {:error, reason()}
        when acc: term()
  def reduce(root, name, max, acc, fun) when is_function(fun, 2) do
    with {:ok, handle, _size} <- open(root, name) do
      try do
        reduce_chunks(handle, max, 0, acc, fun)
      after
        close(handle)
      end
    end
  end

  @doc "The SHA-256 (hex) of the regular file `name`, of at most `max` bytes; `nil`: none, or it can't be read."
  @spec sha256(Path.t(), String.t(), non_neg_integer()) :: String.t() | nil
  def sha256(root, name, max) do
    case reduce(root, name, max, :crypto.hash_init(:sha256), &:crypto.hash_update(&2, &1)) do
      {:ok, hash} -> hash |> :crypto.hash_final() |> Base.encode16(case: :lower)
      {:error, _reason} -> nil
    end
  end

  defp reduce_chunks(handle, max, total, acc, fun) do
    case read_chunk(handle) do
      {:ok, ""} -> {:ok, acc}
      {:ok, data} when total + byte_size(data) > max -> {:error, :too_large}
      {:ok, data} -> reduce_chunks(handle, max, total + byte_size(data), fun.(data, acc), fun)
      {:error, _} = error -> error
    end
  end

  @doc """
  The regular file `name` opened to read, and its size: `read_chunk/1` and `pread/3` read it, `close/1` closes it (so
  does the end of the process that opened it).
  """
  @spec open(Path.t(), String.t()) :: {:ok, handle(), non_neg_integer()} | {:error, reason()}
  def open(root, name) do
    with {:ok, request} <- target(@op_open_read, root, name),
         {:ok, handle, <<size::64>>} <- call({:open, request}) do
      {:ok, handle, size}
    end
  end

  @doc "The next piece of an open file, at most 256 KiB; `\"\"` at its end."
  @spec read_chunk(handle()) :: {:ok, binary()} | {:error, reason()}
  def read_chunk(handle), do: call({:handle, handle, @op_read, <<@chunk::32>>, false})

  @doc "At most `count` bytes (up to 256 KiB) of an open file from `offset` on; fewer at its end."
  @spec pread(handle(), non_neg_integer(), non_neg_integer()) :: {:ok, binary()} | {:error, reason()}
  def pread(handle, offset, count) when count <= @chunk do
    call({:handle, handle, @op_pread, <<offset::64, count::32>>, false})
  end

  @doc "Closes an open file (one being written: its temporary file is deleted, nothing replaced)."
  @spec close(handle()) :: :ok
  def close(handle) do
    _ = call({:handle, handle, @op_close, <<>>, true})
    :ok
  end

  @doc """
  The attributes of `name` itself (a link is one, not followed): `{:error, :enoent}` where nothing is, an error
  where a link or no folder is on the way.
  """
  @spec stat(Path.t(), String.t()) :: {:ok, attributes()} | {:error, reason()}
  def stat(root, name) do
    with {:ok, request} <- target(@op_stat, root, name),
         {:ok, answer} <- call({:request, request}),
         {attributes, ""} <- attributes(answer) do
      {:ok, attributes}
    else
      {:error, _} = error -> error
      _ -> {:error, :bad_answer}
    end
  end

  @doc "`name`'s attributes if it is a regular file (not a link to one); `nil`: it isn't, or it isn't there."
  @spec file(Path.t(), String.t()) :: attributes() | nil
  def file(root, name) do
    case stat(root, name) do
      {:ok, %{type: :regular} = attributes} -> attributes
      _ -> nil
    end
  end

  @doc """
  The regular files in folder `name` (`""`: `root`) with their attributes; none where it is no folder, or a link to one,
  or can't be read.
  """
  @spec files(Path.t(), String.t()) :: %{String.t() => attributes()}
  def files(root, name \\ "") do
    case list(root, name) do
      {:ok, entries} -> for {entry, %{type: :regular} = attributes} <- entries, into: %{}, do: {entry, attributes}
      {:error, _} -> %{}
    end
  end

  @doc "Everything in folder `name` (`\"\"`: `root`) with its attributes, links and folders too (not followed)."
  @spec list(Path.t(), String.t()) :: {:ok, %{String.t() => attributes()}} | {:error, reason()}
  def list(root, name) do
    with {:ok, root_text} <- text(Path.expand(root)),
         {:ok, parts} <- parts(name),
         {:ok, folder} <- text(Enum.join(parts, "/")),
         {:ok, <<count::32, rest::binary>>} <- call({:request, [@op_list, root_text, folder]}) do
      entries(rest, count, %{})
    else
      {:error, _} = error -> error
      {:ok, _} -> {:error, :bad_answer}
    end
  end

  defp entries("", 0, acc), do: {:ok, acc}

  defp entries(<<size::16, name::binary-size(size), rest::binary>>, count, acc) when count > 0 do
    case attributes(rest) do
      {attributes, rest} -> entries(rest, count - 1, Map.put(acc, name, attributes))
      :error -> {:error, :bad_answer}
    end
  end

  defp entries(_rest, _count, _acc), do: {:error, :bad_answer}

  defp attributes(<<type, size::64, seconds::64-signed, nanos::32, mode::16, gid::32, rest::binary>>) do
    {%{type: type_of(type), size: size, mtime: seconds * 1_000_000_000 + nanos, mode: mode, gid: gid}, rest}
  end

  defp attributes(_answer), do: :error

  defp type_of(1), do: :regular
  defp type_of(2), do: :directory
  defp type_of(3), do: :symlink
  defp type_of(_type), do: :other

  @doc """
  Writes `name` anew: as `<name>.new` (whatever had that name before goes, unfollowed), created new, then renamed over
  `name` at once (a link there is replaced, not followed). A reader has the file of before or this one. `content` is
  the bytes, or a function given a `t:writer/0` to write them piece by piece (a failed piece ends the write: nothing is
  replaced, the error is the answer; a raise in it is raised on, nothing replaced either).
  """
  @spec write(Path.t(), String.t(), iodata() | (writer() -> any())) :: :ok | {:error, reason()}
  def write(root, name, content) do
    with {:ok, request} <- target(@op_open_write, root, name),
         {:ok, handle, ""} <- call({:open, request}) do
      fill(handle, content)
    end
  end

  defp fill(handle, content) when is_function(content, 1) do
    ref = make_ref()

    writer = fn data ->
      case put(handle, data) do
        :ok -> :ok
        {:error, reason} -> throw({ref, reason})
      end
    end

    try do
      _ = content.(writer)
      commit(handle)
    catch
      :throw, {^ref, reason} ->
        close(handle)
        {:error, reason}

      kind, reason ->
        close(handle)
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
  end

  defp fill(handle, content) do
    case put(handle, content) do
      :ok ->
        commit(handle)

      {:error, _} = error ->
        close(handle)
        error
    end
  end

  defp put(handle, data), do: data |> IO.iodata_to_binary() |> put_chunks(handle)

  defp put_chunks(<<>>, _handle), do: :ok

  defp put_chunks(<<chunk::binary-size(@chunk), rest::binary>>, handle) do
    with :ok <- put_chunk(handle, chunk), do: put_chunks(rest, handle)
  end

  defp put_chunks(chunk, handle), do: put_chunk(handle, chunk)

  defp put_chunk(handle, chunk) do
    with {:ok, ""} <- call({:handle, handle, @op_write, chunk, false}), do: :ok
  end

  defp commit(handle) do
    with {:ok, ""} <- call({:handle, handle, @op_commit, <<>>, true}), do: :ok
  end

  @doc """
  Folder `name` (each level of it) made where it isn't, and refused where it is no folder, or a link to one. Each
  level is made in the level above as it was opened (`mkdirat`), never through a path.
  """
  @spec folder(Path.t(), String.t()) :: :ok | {:error, reason()}
  def folder(root, name) do
    with {:ok, root_text} <- text(Path.expand(root)),
         {:ok, parts} <- parts(name),
         {:ok, folder} <- text(Enum.join(parts, "/")),
         {:ok, ""} <- call({:request, [@op_mkdir, root_text, folder]}) do
      :ok
    end
  end

  @doc "Moves `from` to `to` (a rename, of whatever is there: not followed), both in one folder under `root`."
  @spec move(Path.t(), String.t(), String.t()) :: :ok | {:error, reason()}
  def move(root, from, to) do
    with {:ok, root_text} <- text(Path.expand(root)),
         {:ok, folder, from_leaf} <- split(from),
         {:ok, to_leaf} <- same_folder(split(to), folder),
         {:ok, folder_text} <- text(Enum.join(folder, "/")),
         {:ok, from_text} <- text(from_leaf),
         {:ok, to_text} <- text(to_leaf),
         {:ok, ""} <- call({:request, [@op_move, root_text, folder_text, from_text, to_text]}) do
      :ok
    end
  end

  # Only within one folder
  defp same_folder({:ok, folder, leaf}, folder), do: {:ok, leaf}
  defp same_folder({:ok, _other, _leaf}, _folder), do: {:error, :not_one_folder}
  defp same_folder(error, _folder), do: error

  @doc "Deletes `name` and, if it is a folder (not a link to one), everything in it; nothing behind a link."
  @spec delete(Path.t(), String.t()) :: :ok | {:error, reason()}
  def delete(root, name) do
    with {:ok, request} <- target(@op_delete, root, name),
         {:ok, ""} <- call({:request, request}) do
      :ok
    end
  end

  @doc """
  Deletes `path` and everything in it without following a link (`delete/2` in its parent): a folder Archipelago's
  user wrote into (a temporary one, a session's), whose parent it can't write. Nothing there: nothing to do.
  """
  @spec delete_tree(Path.t()) :: :ok | {:error, reason()}
  def delete_tree(path) do
    path = Path.expand(path)
    parent = Path.dirname(path)
    if File.dir?(parent), do: delete(parent, Path.basename(path)), else: :ok
  end

  @doc """
  `name` given to group `gid` (`nil`: its group kept) with `mode` (setgid included), each only where it isn't so
  already: through the file opened without following a link (`fchown`, `fchmod`). A link is left as it is, and so is
  anything but a file or a folder (a FIFO). The helper's part of `Randogeddon.Gateway.ProcessUser.give/3`.
  """
  @spec give(Path.t(), String.t(), non_neg_integer() | nil, non_neg_integer()) :: :ok | {:error, reason()}
  def give(root, name, gid, mode) when mode in 0..0o7777 do
    group = gid || @keep_group

    with {:ok, request} <- target(@op_give, root, name),
         {:ok, ""} <- call({:request, [request, <<group::32, mode::16>>]}) do
      :ok
    end
  end

  # The request's start: the operation, the root and the name (not empty)
  defp target(op, root, name) do
    with {:ok, root_text} <- text(Path.expand(root)),
         {:ok, folder, leaf} <- split(name),
         {:ok, name_text} <- text(Enum.join(folder ++ [leaf], "/")) do
      {:ok, [op, root_text, name_text]}
    end
  end

  defp parts(name) when is_binary(name) do
    parts = name |> String.split("/") |> Enum.reject(&(&1 == ""))

    if Enum.any?(parts, &(&1 in [".", ".."] or String.contains?(&1, <<0>>))) do
      {:error, :bad_name}
    else
      {:ok, parts}
    end
  end

  defp split(name) do
    case parts(name) do
      {:ok, []} -> {:error, :bad_name}
      {:ok, parts} -> {:ok, Enum.drop(parts, -1), List.last(parts)}
      error -> error
    end
  end

  defp text(value) when byte_size(value) <= @max_path, do: {:ok, <<byte_size(value)::16, value::binary>>}
  defp text(_value), do: {:error, :bad_name}

  defp call(message) do
    GenServer.call(__MODULE__, message, @call_timeout)
  catch
    :exit, {:timeout, _} -> {:error, :timeout}
    :exit, _ -> {:error, :unavailable}
  end

  # The server: the helper's port (nil until a request needs it), its run (a handle of an earlier one is closed), and
  # the open handles by their owners

  @impl GenServer
  @spec init(:ok) :: {:ok, map()}
  def init(:ok) do
    # A port that ends abnormally (its pipe broken) is an exit signal: seen as the helper's end, not this server's
    Process.flag(:trap_exit, true)
    {:ok, %{port: nil, epoch: 0, handles: %{}, owners: %{}}}
  end

  @impl GenServer
  @spec handle_call(term(), GenServer.from(), map()) :: {:reply, term(), map()}
  def handle_call({:request, request}, _from, state) do
    {answer, state} = exchange(request, state)
    {:reply, answer, state}
  end

  def handle_call({:open, request}, {owner, _tag}, state) do
    case exchange(request, state) do
      {{:ok, <<id::32, rest::binary>>}, state} ->
        {:reply, {:ok, {:shared_folder, state.epoch, id}, rest}, own(state, id, owner)}

      {{:ok, _answer}, state} ->
        {:reply, {:error, :bad_answer}, state}

      {error, state} ->
        {:reply, error, state}
    end
  end

  def handle_call({:handle, {:shared_folder, epoch, id}, op, body, finishing}, _from, state) do
    if epoch == state.epoch and Map.has_key?(state.handles, id) do
      {answer, state} = exchange([op, <<id::32>>, body], state)
      state = if finishing, do: disown(state, id), else: state
      {:reply, answer, state}
    else
      {:reply, {:error, :closed}, state}
    end
  end

  @impl GenServer
  @spec handle_info(term(), map()) :: {:noreply, map()}
  def handle_info({port, {:exit_status, status}}, %{port: port} = state), do: {:noreply, ended(state, status)}
  def handle_info({:EXIT, port, reason}, %{port: port} = state), do: {:noreply, ended(state, reason)}

  def handle_info({:DOWN, _ref, :process, owner, _reason}, state) do
    ids = for {id, ^owner} <- state.handles, do: id

    state =
      Enum.reduce(ids, state, fn id, state ->
        {_answer, state} = exchange([@op_close, <<id::32>>], state)
        disown(state, id)
      end)

    {:noreply, %{state | owners: Map.delete(state.owners, owner)}}
  end

  # What an earlier helper still said, and the end of a port closed on purpose
  def handle_info(_message, state), do: {:noreply, state}

  @impl GenServer
  @spec terminate(term(), map()) :: :ok
  def terminate(_reason, %{port: port}) when is_port(port) do
    # Its input's end ends it
    _ = close_port(port)
    :ok
  end

  def terminate(_reason, _state), do: :ok

  defp own(state, id, owner) do
    owners = Map.put_new_lazy(state.owners, owner, fn -> Process.monitor(owner) end)
    %{state | handles: Map.put(state.handles, id, owner), owners: owners}
  end

  defp disown(state, id) do
    {owner, handles} = Map.pop(state.handles, id)

    if owner != nil and not Enum.any?(handles, fn {_id, other} -> other == owner end) do
      {ref, owners} = Map.pop(state.owners, owner)
      _ = ref && Process.demonitor(ref, [:flush])
      %{state | handles: handles, owners: owners}
    else
      %{state | handles: handles}
    end
  end

  defp exchange(request, state) do
    case ensure_port(state) do
      {:ok, state} -> send_request(request, state)
      {:error, reason} -> {{:error, reason}, state}
    end
  end

  defp ensure_port(%{port: nil} = state) do
    case helper() do
      nil -> {:error, :unavailable}
      path -> open_port(path, state)
    end
  end

  defp ensure_port(state), do: {:ok, state}

  defp open_port(path, state) do
    port = Port.open({:spawn_executable, path}, [{:packet, 4}, :binary, :exit_status, :use_stdio, :hide])
    {:ok, %{state | port: port, epoch: state.epoch + 1, handles: %{}}}
  rescue
    error ->
      Logger.error("The shared folders' helper #{path} can't be started: #{Exception.message(error)}")
      {:error, :unavailable}
  end

  defp send_request(request, %{port: port} = state) do
    true = Port.command(port, request)
    await_answer(state)
  rescue
    ArgumentError -> {{:error, :unavailable}, ended(state, :closed)}
  end

  defp await_answer(%{port: port} = state) do
    receive do
      {^port, {:data, <<0, result::binary>>}} -> {{:ok, result}, state}
      {^port, {:data, <<1, reason::binary>>}} -> {{:error, Map.get(@reason_names, reason, reason)}, state}
      {^port, {:data, _answer}} -> {{:error, :bad_answer}, stop(state, :bad_answer)}
      {^port, {:exit_status, status}} -> {{:error, :unavailable}, ended(state, status)}
      {:EXIT, ^port, reason} -> {{:error, :unavailable}, ended(state, reason)}
    after
      @request_timeout -> {{:error, :timeout}, stop(state, :timeout)}
    end
  end

  # The helper ended at once (it may hang in a system call: its input's end wouldn't end it), then seen as ended
  defp stop(%{port: port} = state, why) do
    case Port.info(port, :os_pid) do
      {:os_pid, os_pid} -> Processes.kill([Integer.to_string(os_pid)])
      nil -> :ok
    end

    _ = close_port(port)
    ended(state, why)
  end

  defp close_port(port) do
    Port.close(port)
  rescue
    ArgumentError -> true
  end

  # Every handle of that run is closed with it; the next request starts a new one
  defp ended(state, why) do
    Logger.warning("The shared folders' helper ended (#{inspect(why)}): started again at the next request")
    Enum.each(state.owners, fn {_owner, ref} -> Process.demonitor(ref, [:flush]) end)
    %{state | port: nil, handles: %{}, owners: %{}}
  end
end
