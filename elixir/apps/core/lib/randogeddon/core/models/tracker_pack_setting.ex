defmodule Randogeddon.Core.Models.TrackerPackSetting do
  @moduledoc """
  `PUT /internal/trackerpacks/{pack}`: the game a pack is for (`nil`: none), its variant (`nil`: the one it has, else
  its first) and whether a slot of that game gets it (shared's TrackerPacks.kt `TrackerPackSetting`). Its sample is
  in contract/gateway/tracker_pack_setting.json.
  """

  alias Randogeddon.Core.ApiJson

  defstruct game: nil, variant: nil, in_use: false

  @type t :: %__MODULE__{game: String.t() | nil, variant: String.t() | nil, in_use: boolean()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = setting) do
    ApiJson.encode_object(%{"game" => setting.game, "variant" => setting.variant, "inUse" => setting.in_use})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, game} <- ApiJson.optional_string(object, "game"),
         {:ok, variant} <- ApiJson.optional_string(object, "variant"),
         {:ok, in_use} <- ApiJson.boolean(object, "inUse", false) do
      {:ok, %__MODULE__{game: game, variant: variant, in_use: in_use}}
    end
  end
end
