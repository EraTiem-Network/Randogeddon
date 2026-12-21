defmodule Randogeddon.Core.Models.SeedUpload do
  @moduledoc """
  `POST /internal/seeds`: a seed generated elsewhere, the `AP_<seed>.zip` of Archipelago's Launcher (or Generate.py),
  base64 (shared's Seeds.kt `SeedUpload`); `ap_version` the release that serves it, `nil`: the gateway's newest. Its
  sample: contract/gateway/seed_upload.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:file_name, :base64]
  defstruct [:file_name, :base64, ap_version: nil]

  @type t :: %__MODULE__{file_name: String.t(), base64: String.t(), ap_version: String.t() | nil}

  @doc "As `ApiJson` writes it: `apVersion` left out when `nil`."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = upload) do
    ApiJson.encode_object(%{
      "fileName" => upload.file_name,
      "base64" => upload.base64,
      "apVersion" => upload.ap_version
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, file_name} <- ApiJson.string(object, "fileName", :required),
         {:ok, base64} <- ApiJson.string(object, "base64", :required),
         {:ok, ap_version} <- ApiJson.optional_string(object, "apVersion") do
      {:ok, %__MODULE__{file_name: file_name, base64: base64, ap_version: ap_version}}
    end
  end
end
