defmodule Randogeddon.Core.Models.SeedInstall do
  @moduledoc """
  `POST /internal/sessions/{id}/seed`: the uploaded seed kept under `token` becomes the session's (shared's Seeds.kt
  `SeedInstall`). Its sample: contract/gateway/seed_install.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:token]
  defstruct [:token]

  @type t :: %__MODULE__{token: String.t()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{token: token}), do: ApiJson.encode_object(%{"token" => token})

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, token} <- ApiJson.string(object, "token", :required) do
      {:ok, %__MODULE__{token: token}}
    end
  end
end
