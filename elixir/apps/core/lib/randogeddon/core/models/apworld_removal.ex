defmodule Randogeddon.Core.Models.ApworldRemoval do
  @moduledoc """
  `POST /internal/apworlds/remove` (shared's Apworlds.kt `ApworldRemoval`): uploaded files out of a release's library,
  together. Its sample: contract/gateway/apworld_removal.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:release, :files]
  defstruct [:release, :files]

  @type t :: %__MODULE__{release: String.t(), files: [String.t()]}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = removal) do
    ApiJson.encode_object(%{"release" => removal.release, "files" => removal.files})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, files} <- ApiJson.list(object, "files", :required, &ApiJson.string_value/1) do
      {:ok, %__MODULE__{release: release, files: files}}
    end
  end
end
