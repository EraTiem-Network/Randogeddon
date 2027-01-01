defmodule Randogeddon.Core.Models.ApworldRemoval do
  @moduledoc """
  `POST /internal/apworlds/remove`: uploaded files out of a release's library, and replaced `versions` still kept (by
  their SHA-256; refused while a session uses one), together. Its sample:
  contract/gateway/apworld_removal.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:release, :files]
  defstruct [:release, :files, versions: []]

  @type t :: %__MODULE__{release: String.t(), files: [String.t()], versions: [String.t()]}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = removal) do
    ApiJson.encode_object(%{
      "release" => removal.release,
      "files" => removal.files,
      "versions" => removal.versions
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, files} <- ApiJson.list(object, "files", :required, &ApiJson.string_value/1),
         {:ok, versions} <- ApiJson.list(object, "versions", [], &ApiJson.string_value/1) do
      {:ok, %__MODULE__{release: release, files: files, versions: versions}}
    end
  end
end
