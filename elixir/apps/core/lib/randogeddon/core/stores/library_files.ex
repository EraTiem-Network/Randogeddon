defmodule Randogeddon.Core.Stores.LibraryFiles do
  @moduledoc """
  The uploaded files every session shares, by their folder and name in the gateway's data directory: the APWorlds
  (`apworlds/<release>`) and the tracker packs (`trackerpacks/<id>`). Only the gateway reads and writes them
  (`Randogeddon.Gateway.KeptLibrary`).
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.FileParts

  @table {"library_files", "library_file_parts", "folder"}

  @typedoc "A file's bytes' number and their SHA-256 (hex)."
  @type file :: %{size: non_neg_integer(), hash: String.t()}

  @doc "The folders under `parent` (`apworlds`), by their name there, with their files by name."
  @spec all(String.t()) :: %{optional(String.t()) => %{optional(String.t()) => file()}}
  def all(parent) do
    statement = "SELECT folder, name, size, hash FROM library_files WHERE starts_with(folder, $1)"

    fn -> Database.rows(statement, [parent <> "/"]) end
    |> Database.transaction()
    |> Enum.group_by(
      fn [folder | _file] -> String.replace_prefix(folder, parent <> "/", "") end,
      fn [_folder, name, size, hash] -> {name, %{size: size, hash: hash}} end
    )
    |> Map.new(fn {folder, files} -> {folder, Map.new(files)} end)
  end

  @doc "`folder`'s file `name`, whole; `nil`: none."
  @spec read(String.t(), String.t()) :: binary() | nil
  def read(folder, name), do: FileParts.read(@table, folder, name)

  @doc "`folder`'s file `name` read part by part into `acc`."
  @spec reduce(String.t(), String.t(), acc, (binary(), acc -> acc)) :: acc when acc: term()
  def reduce(folder, name, acc, fun), do: FileParts.reduce(@table, folder, name, acc, fun)

  @doc """
  Each `{folder, name, reader}` in place of the file of its name, each `{folder, name, nil}` gone: all of it or, where
  one can't be read, nothing.
  """
  @spec change([{String.t(), String.t(), FileParts.reader() | nil}]) :: :ok | {:error, term()}
  def change(files) do
    FileParts.all(fn ->
      Enum.each(files, fn
        {folder, name, nil} -> FileParts.delete(@table, folder, name)
        {folder, name, reader} -> FileParts.write(@table, folder, name, reader)
      end)
    end)
  end

  @doc "`folder`'s files go; whether it had any."
  @spec delete(String.t()) :: boolean()
  def delete(folder) do
    Database.transaction(fn ->
      Database.rows("DELETE FROM library_files WHERE folder = $1 RETURNING 1", [folder]) != []
    end)
  end
end
