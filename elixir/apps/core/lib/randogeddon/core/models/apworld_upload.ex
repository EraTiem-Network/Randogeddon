defmodule Randogeddon.Core.Models.ApworldUpload do
  @moduledoc """
  `POST /internal/apworlds` (shared's Apworlds.kt `ApworldUpload`, with `ApworldUploadFile`): APWorld files for a
  release's library, base64, taken in together (the release lists its games once); `replace`: what they would replace
  (the conflicts of an earlier try) goes. Answered by `Randogeddon.Core.Models.ApworldResults`. Its sample:
  contract/gateway/apworld_upload.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:release, :files]
  defstruct [:release, :files, replace: false]

  @typedoc "One file of an upload (shared's `ApworldUploadFile`)."
  @type file :: %{file_name: String.t(), base64: String.t()}

  @type t :: %__MODULE__{release: String.t(), files: [file()], replace: boolean()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = upload) do
    ApiJson.encode_object(%{
      "release" => upload.release,
      "files" => Enum.map(upload.files, &%{"fileName" => &1.file_name, "base64" => &1.base64}),
      "replace" => upload.replace
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, release} <- ApiJson.string(object, "release", :required),
         {:ok, files} <- ApiJson.list(object, "files", :required, &file/1),
         {:ok, replace} <- ApiJson.boolean(object, "replace", false) do
      {:ok, %__MODULE__{release: release, files: files, replace: replace}}
    end
  end

  defp file(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, file_name} <- ApiJson.string(object, "fileName", :required),
         {:ok, base64} <- ApiJson.string(object, "base64", :required) do
      {:ok, %{file_name: file_name, base64: base64}}
    end
  end
end
