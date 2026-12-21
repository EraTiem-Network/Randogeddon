defmodule Randogeddon.Core.Models.SlotFiles do
  @moduledoc """
  The seed's files of the slots (patches, mods) for the players to download through the tracker (shared's
  Connection.kt `SlotFiles` and `SlotFile`; `GET /internal/sessions/{id}/files`): each with its name in the seed, its
  slot's number and its bytes. The slot's name and game are the tracker's to fill in: never written here.
  """

  alias Randogeddon.Core.ApiJson

  @type file :: %{name: String.t(), slot: integer(), size: non_neg_integer()}

  @doc "As `ApiJson` writes it: `{\"files\": [...]}`."
  @spec to_json([file()]) :: String.t()
  def to_json(files) when is_list(files) do
    ApiJson.encode_object(%{
      "files" => Enum.map(files, fn file -> %{"name" => file.name, "slot" => file.slot, "size" => file.size} end)
    })
  end

  @doc """
  As `ApiJson` reads it (the tracker's `GameServerClient.slotFiles`): `files` missing is none, a file's `size` missing
  is 0; the slot's name and game, if any, are left for the tracker to fill in.
  """
  @spec from_json(String.t()) :: {:ok, [file()]} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: ApiJson.list(object, "files", [], &file/1)
  end

  defp file(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, name} <- ApiJson.string(object, "name", :required),
         {:ok, slot} <- ApiJson.integer(object, "slot", :required),
         {:ok, size} <- ApiJson.integer(object, "size", 0, 64) do
      {:ok, %{name: name, slot: slot, size: size}}
    end
  end
end
