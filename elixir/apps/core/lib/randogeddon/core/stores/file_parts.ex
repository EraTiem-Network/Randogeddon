defmodule Randogeddon.Core.Stores.FileParts do
  @moduledoc """
  Files in the database in parts of 1 MB, so none is ever whole in memory: what `Randogeddon.Core.Stores.SessionFiles`
  and `Randogeddon.Core.Stores.LibraryFiles` are made of. A `t:table/0` has a file's size and SHA-256 (hex) by its owner
  and name, a second one its parts, which go with it.
  """

  alias Randogeddon.Core.Database

  @part 1024 * 1024

  @typedoc "The files' table, their parts' table and the column of who a file belongs to (constants, never a user's)."
  @type table :: {files :: String.t(), parts :: String.t(), owner :: String.t()}

  @typedoc "Reads a file in pieces into an accumulator: `reduce.(acc, fun)`, `fun.(piece, acc)`."
  @type reader :: (term(), (binary(), term() -> term()) -> {:ok, term()} | {:error, term()})

  @doc "`fun` (with `write/4`) in one transaction: all of it or, where a file can't be read, nothing."
  @spec all((-> any())) :: :ok | {:error, term()}
  def all(fun) do
    Database.transaction(fn ->
      _ = fun.()
      :ok
    end)
  catch
    :throw, {__MODULE__, reason} -> {:error, reason}
  end

  @doc "What `reader` reads as `owner`'s file `name`, in place of the one there; within `all/1`."
  @spec write(table(), String.t(), String.t(), reader()) :: :ok
  def write({files, _parts, column} = table, owner, name, reader) do
    :ok = delete(table, owner, name)
    insert = "INSERT INTO #{files} (#{column}, name, size, hash) VALUES ($1, $2, 0, '')"
    _ = Database.rows(insert, [owner, name])
    start = %{pieces: [], held: 0, part: 0, size: 0, hash: :crypto.hash_init(:sha256)}

    case reader.(start, &piece({table, owner, name}, &1, &2)) do
      {:ok, read} ->
        read = part({table, owner, name}, read)
        hash = read.hash |> :crypto.hash_final() |> Base.encode16(case: :lower)
        update = "UPDATE #{files} SET size = $3, hash = $4 WHERE #{column} = $1 AND name = $2"
        _ = Database.rows(update, [owner, name, read.size, hash])
        :ok

      {:error, reason} ->
        throw({__MODULE__, reason})
    end
  end

  defp piece(file, bytes, read) do
    size = byte_size(bytes)

    read = %{
      read
      | pieces: [read.pieces, bytes],
        held: read.held + size,
        size: read.size + size,
        hash: :crypto.hash_update(read.hash, bytes)
    }

    if read.held >= @part, do: part(file, read), else: read
  end

  defp part(_file, %{held: 0} = read), do: read

  defp part({{_files, parts, column}, owner, name}, read) do
    insert = "INSERT INTO #{parts} (#{column}, name, part, bytes) VALUES ($1, $2, $3, $4)"
    _ = Database.rows(insert, [owner, name, read.part, IO.iodata_to_binary(read.pieces)])
    %{read | pieces: [], held: 0, part: read.part + 1}
  end

  @doc "`owner`'s file `name` goes; within `all/1`."
  @spec delete(table(), String.t(), String.t()) :: :ok
  def delete({files, _parts, column}, owner, name) do
    _ = Database.rows("DELETE FROM #{files} WHERE #{column} = $1 AND name = $2", [owner, name])
    :ok
  end

  @doc "`owner`'s file `name`, whole (a small one); `nil`: none."
  @spec read(table(), String.t(), String.t()) :: binary() | nil
  def read({files, parts, column}, owner, name) do
    # One statement: the parts of one state of the file
    statement =
      "SELECT p.bytes FROM #{files} f LEFT JOIN #{parts} p USING (#{column}, name) " <>
        "WHERE f.#{column} = $1 AND f.name = $2 ORDER BY p.part"

    case Database.transaction(fn -> Database.rows(statement, [owner, name]) end) do
      [] -> nil
      parts -> parts |> List.flatten() |> Enum.reject(&is_nil/1) |> IO.iodata_to_binary()
    end
  end

  @doc "`owner`'s file `name` read part by part into `acc`."
  @spec reduce(table(), String.t(), String.t(), acc, (binary(), acc -> acc)) :: acc when acc: term()
  def reduce(table, owner, name, acc, fun), do: reduce(table, owner, name, 0, acc, fun)

  defp reduce({_files, parts, column} = table, owner, name, part, acc, fun) do
    statement = "SELECT bytes FROM #{parts} WHERE #{column} = $1 AND name = $2 AND part = $3"

    case Database.transaction(fn -> Database.rows(statement, [owner, name, part]) end) do
      [] -> acc
      [[bytes]] -> reduce(table, owner, name, part + 1, fun.(bytes, acc), fun)
    end
  end
end
