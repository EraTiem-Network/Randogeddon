defmodule Randogeddon.Core.Stores.SessionFiles do
  @moduledoc """
  The sessions' files, by the session's public ID and their name in its folder (`room.json`, `AP_<seed>.zip`,
  `AP_<seed>.apsave`, `generation/players/…`), in parts (`Randogeddon.Core.Stores.FileParts`). The gateway writes them
  (`Randogeddon.Gateway.KeptFiles`), the tracker reads `room.json`. A deleted session's that are kept are under
  `old/<id>-<time>`.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.FileParts

  @table {"session_files", "session_file_parts", "session"}

  @typedoc """
  A kept file: its bytes' number, their SHA-256 (hex) and, of a save, the time of the file it was kept from (ns since
  1970; `nil`: another file).
  """
  @type file :: %{size: non_neg_integer(), hash: String.t(), modified: integer() | nil}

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
  def read(session, name), do: FileParts.read(@table, session, name)

  @doc "`session`'s file `name` read part by part into `acc`."
  @spec reduce(String.t(), String.t(), acc, (binary(), acc -> acc)) :: acc when acc: term()
  def reduce(session, name, acc, fun), do: FileParts.reduce(@table, session, name, acc, fun)

  @doc """
  `files` (names and what reads them) as `session`'s, each in place of the one of its name: all of them or, where one
  can't be read, none. `modified`: the time a save was written (`t:file/0`).
  """
  @spec put(String.t(), [{String.t(), FileParts.reader()}], integer() | nil) :: :ok | {:error, term()}
  def put(session, files, modified \\ nil) do
    FileParts.all(fn -> Enum.each(files, fn {name, reader} -> write(session, name, reader, modified) end) end)
  end

  defp write(session, name, reader, modified) do
    :ok = FileParts.write(@table, session, name, reader)
    update = "UPDATE session_files SET modified = $3 WHERE session = $1 AND name = $2"
    if modified, do: Database.rows(update, [session, name, modified])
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
