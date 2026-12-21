defmodule Randogeddon.Core.Models.TrackerPackResult do
  @moduledoc """
  The answer to `POST /internal/trackerpacks` (shared's TrackerPacks.kt `TrackerPackResult`): the file's name and the
  pack it became, or why not (`error`); `conflict` the pack of the same ID it would replace (it is kept: upload it
  again with `replace`). Its sample is in contract/gateway/tracker_pack_result.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.TrackerPackInfo

  @enforce_keys [:file]
  defstruct [:file, pack: nil, error: nil, conflict: nil]

  @type t :: %__MODULE__{
          file: String.t(),
          pack: TrackerPackInfo.t() | nil,
          error: String.t() | nil,
          conflict: TrackerPackInfo.t() | nil
        }

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = result) do
    ApiJson.encode_object(%{
      "file" => result.file,
      "pack" => result.pack && TrackerPackInfo.to_map(result.pack),
      "error" => result.error,
      "conflict" => result.conflict && TrackerPackInfo.to_map(result.conflict)
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, file} <- ApiJson.string(object, "file", :required),
         {:ok, pack} <- info(object, "pack"),
         {:ok, error} <- ApiJson.optional_string(object, "error"),
         {:ok, conflict} <- info(object, "conflict") do
      {:ok, %__MODULE__{file: file, pack: pack, error: error, conflict: conflict}}
    end
  end

  defp info(object, key) do
    case Map.get(object, key) do
      nil -> {:ok, nil}
      value -> with {:error, why} <- TrackerPackInfo.from_map(value), do: {:error, "#{key}: #{why}"}
    end
  end
end
