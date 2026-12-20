defmodule Randogeddon.Core.Models.ApworldTry do
  @moduledoc """
  `POST /internal/apworlds/try` (shared's Apworlds.kt `ApworldTry`): copies the APWorld `file` of `from`'s library to
  `release`'s, to try it there. Answered by one result (`Randogeddon.Core.Models.ApworldResults.result_json/1`). Its
  sample: contract/gateway/apworld_try.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:release, :from, :file]
  defstruct [:release, :from, :file]

  @type t :: %__MODULE__{release: String.t(), from: String.t(), file: String.t()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = request) do
    ApiJson.encode_object(%{"release" => request.release, "from" => request.from, "file" => request.file})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, from} <- ApiJson.string(object, "from", :required),
         {:ok, file} <- ApiJson.string(object, "file", :required) do
      {:ok, %__MODULE__{release: release, from: from, file: file}}
    end
  end
end
