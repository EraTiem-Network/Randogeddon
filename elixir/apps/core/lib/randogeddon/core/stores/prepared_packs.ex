defmodule Randogeddon.Core.Stores.PreparedPacks do
  @moduledoc """
  The tracker packs as the gateway prepared them, for the tracker: by the pack's ID its `pack.json`
  (`Randogeddon.Core.Models.PreparedPack`) and the images that names (`maps/…`, `items/…`, their names with their
  hashes: the same name is the same image). Copied from the gateway's folder, so in no dump: its start brings what is
  missing.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.FileParts

  @table {"prepared_packs", "prepared_pack_parts", "pack"}
  @json "pack.json"

  @doc "The hash of each pack's `pack.json`, by its ID: whether it changed, without reading it."
  @spec heads() :: %{optional(String.t()) => String.t()}
  def heads do
    fn -> Database.rows("SELECT pack, hash FROM prepared_packs WHERE name = $1", [@json]) end
    |> Database.transaction()
    |> Map.new(fn [pack, hash] -> {pack, hash} end)
  end

  @doc "Pack `id`'s `pack.json`; `nil`: none."
  @spec json(String.t()) :: String.t() | nil
  def json(id), do: FileParts.read(@table, id, @json)

  @doc "Pack `id`'s image `name`; `nil`: none."
  @spec image(String.t(), String.t()) :: binary() | nil
  def image(_id, @json), do: nil
  def image(id, name), do: FileParts.read(@table, id, name)

  @doc "Pack `id` is `json` with `images` (by name) from now on, at once; or why one can't be read."
  @spec put(String.t(), String.t(), %{optional(String.t()) => FileParts.reader()}) :: :ok | {:error, term()}
  def put(id, json, images) do
    FileParts.all(fn ->
      there = List.flatten(Database.rows("SELECT name FROM prepared_packs WHERE pack = $1", [id]))
      gone = Enum.reject(there, &is_map_key(images, &1))
      Enum.each(gone, &FileParts.delete(@table, id, &1))
      Enum.each(Map.drop(images, there), fn {name, reader} -> FileParts.write(@table, id, name, reader) end)
      FileParts.write(@table, id, @json, fn acc, fun -> {:ok, fun.(json, acc)} end)
    end)
  end

  @doc "Pack `id` goes."
  @spec delete(String.t()) :: :ok
  def delete(id) do
    Database.transaction(fn ->
      _ = Database.rows("DELETE FROM prepared_packs WHERE pack = $1", [id])
      :ok
    end)
  end
end
