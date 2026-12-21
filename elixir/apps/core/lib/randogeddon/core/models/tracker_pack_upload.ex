defmodule Randogeddon.Core.Models.TrackerPackUpload do
  @moduledoc """
  `POST /internal/trackerpacks`: a PopTracker pack (a zip) an Administrator uploads, base64; `replace` lets it take
  the place of a pack of the same ID (shared's TrackerPacks.kt `TrackerPackUpload`). Its sample is in
  contract/gateway/tracker_pack_upload.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:file_name, :base64]
  defstruct [:file_name, :base64, replace: false]

  @type t :: %__MODULE__{file_name: String.t(), base64: String.t(), replace: boolean()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = upload) do
    ApiJson.encode_object(%{"fileName" => upload.file_name, "base64" => upload.base64, "replace" => upload.replace})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, file_name} <- ApiJson.string(object, "fileName", :required),
         {:ok, base64} <- ApiJson.string(object, "base64", :required),
         {:ok, replace} <- ApiJson.boolean(object, "replace", false) do
      {:ok, %__MODULE__{file_name: file_name, base64: base64, replace: replace}}
    end
  end
end
