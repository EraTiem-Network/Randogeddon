defmodule Randogeddon.Core.Stores.SessionFiles do
  @moduledoc """
  The sessions' files, by the session's public ID and their name in its folder (`room.json`, `AP_<seed>.zip`,
  `AP_<seed>.apsave`, `generation/players/…`), in parts of 1 MB so none is ever whole in memory. The gateway writes them
  (`Randogeddon.Gateway.KeptFiles`), the tracker reads `room.json`. A deleted session's that are kept are under
  `old/<id>-<time>`.
  """

  alias Randogeddon.Core.Database

  @part 1024 * 1024

  @typedoc """
  A kept file: its bytes' number, their SHA-256 (hex) and, of a save, the time of the file it was kept from (ns since
  1970; `nil`: another file).
  """
  @type file :: %{size: non_neg_integer(), hash: String.t(), modified: integer() | nil}

  @typedoc "Reads a file in pieces into an accumulator: `reduce.(acc, fun)`, `fun.(piece, acc)`."
  @type reader :: (term(), (binary(), term() -> term()) -> {:ok, term()} | {:error, term()})

  @doc "Every session with files, with them by name."
  @spec all() :: %{optional(String.t()) => %{optional(String.t()) => file()}}
  def all do
    fn -> Database.rows("SELECT session, name, size, hash, modified FROM session_files") end
    |> Database.transaction()
    |> Enum.group_by(&hd/1, fn [_session | file] -> file(file) end)
    |> Map.new(fn {session, files} -> {session, Map.new(files)} end)
  end

  @doc "`session`'s files by name."
  @spec of(String.t()) :: %{optional(String.t()) => file()}
  def of(session) do
    fn -> Database.rows("SELECT name, size, hash, modified FROM session_files WHERE session = $1", [session]) end
    |> Database.transaction()
    |> Map.new(&file/1)
  end

  defp file([name, size, hash, modified]), do: {name, %{size: size, hash: hash, modified: modified}}

  @doc "The hash of each session's file `name`, by session: whether it changed, without reading it."
  @spec hashes(String.t()) :: %{optional(String.t()) => String.t()}
  def hashes(name) do
    fn -> Database.rows("SELECT session, hash FROM session_files WHERE name = $1", [name]) end
    |> Database.transaction()
    |> Map.new(fn [session, hash] -> {session, hash} end)
  end

  @doc "`session`'s file `name`, whole (a small one); `nil`: none."
  @spec read(String.t(), String.t()) :: binary() | nil
  def read(session, name) do
    # One statement: the parts of one state of the file
    statement =
      "SELECT p.bytes FROM session_files f LEFT JOIN session_file_parts p USING (session, name) " <>
        "WHERE f.session = $1 AND f.name = $2 ORDER BY p.part"

    case Database.transaction(fn -> Database.rows(statement, [session, name]) end) do
      [] -> nil
      parts -> parts |> List.flatten() |> Enum.reject(&is_nil/1) |> IO.iodata_to_binary()
    end
  end

  @doc "`session`'s file `name` read part by part into `acc`."
  @spec reduce(String.t(), String.t(), acc, (binary(), acc -> acc)) :: acc when acc: term()
  def reduce(session, name, acc, fun), do: reduce(session, name, 0, acc, fun)

  defp reduce(session, name, part, acc, fun) do
    statement = "SELECT bytes FROM session_file_parts WHERE session = $1 AND name = $2 AND part = $3"

    case Database.transaction(fn -> Database.rows(statement, [session, name, part]) end) do
      [] -> acc
      [[bytes]] -> reduce(session, name, part + 1, fun.(bytes, acc), fun)
    end
  end

  @doc """
  `files` (names and what reads them) as `session`'s, each in place of the one of its name: all of them or, where one
  can't be read, none. `modified`: the time a save was written (`t:file/0`).
  """
  @spec put(String.t(), [{String.t(), reader()}], integer() | nil) :: :ok | {:error, term()}
  def put(session, files, modified \\ nil) do
    Database.transaction(fn -> Enum.each(files, fn {name, reader} -> write(session, name, reader, modified) end) end)
  catch
    :throw, {__MODULE__, reason} -> {:error, reason}
  end

  defp write(session, name, reader, modified) do
    _ = Database.rows("DELETE FROM session_files WHERE session = $1 AND name = $2", [session, name])
    insert = "INSERT INTO session_files (session, name, size, hash, modified) VALUES ($1, $2, 0, '', $3)"
    _ = Database.rows(insert, [session, name, modified])
    start = %{pieces: [], held: 0, part: 0, size: 0, hash: :crypto.hash_init(:sha256)}

    case reader.(start, &piece(session, name, &1, &2)) do
      {:ok, read} ->
        read = part(session, name, read)
        hash = read.hash |> :crypto.hash_final() |> Base.encode16(case: :lower)
        update = "UPDATE session_files SET size = $3, hash = $4 WHERE session = $1 AND name = $2"
        Database.rows(update, [session, name, read.size, hash])

      {:error, reason} ->
        throw({__MODULE__, reason})
    end
  end

  defp piece(session, name, bytes, read) do
    size = byte_size(bytes)

    read = %{
      read
      | pieces: [read.pieces, bytes],
        held: read.held + size,
        size: read.size + size,
        hash: :crypto.hash_update(read.hash, bytes)
    }

    if read.held >= @part, do: part(session, name, read), else: read
  end

  defp part(_session, _name, %{held: 0} = read), do: read

  defp part(session, name, read) do
    insert = "INSERT INTO session_file_parts (session, name, part, bytes) VALUES ($1, $2, $3, $4)"
    _ = Database.rows(insert, [session, name, read.part, IO.iodata_to_binary(read.pieces)])
    %{read | pieces: [], held: 0, part: read.part + 1}
  end

  @doc "`session`'s files are under `kept` from now on (deleted, but kept); whether it had any."
  @spec rename(String.t(), String.t()) :: boolean()
  def rename(session, kept),
    do: changed("UPDATE session_files SET session = $2 WHERE session = $1 RETURNING 1", [session, kept])

  @doc "`session`'s files go; whether it had any."
  @spec delete(String.t()) :: boolean()
  def delete(session), do: changed("DELETE FROM session_files WHERE session = $1 RETURNING 1", [session])

  defp changed(statement, params), do: Database.transaction(fn -> Database.rows(statement, params) != [] end)
end
