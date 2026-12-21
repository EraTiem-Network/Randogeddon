defmodule Randogeddon.Core.Models.GameIconResult do
  @moduledoc """
  What a game icon's upload did (shared's GameIcons.kt `GameIconResult`): the icons as they are after it, and `error`
  why it wasn't taken (`nil`: it was). Its sample: contract/gateway/game_icon_result.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.GameIcon

  defstruct icons: [], error: nil

  @type t :: %__MODULE__{icons: [GameIcon.t()], error: String.t() | nil}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = result) do
    ApiJson.encode_object(%{"icons" => Enum.map(result.icons, &GameIcon.to_map/1), "error" => result.error})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, icons} <- ApiJson.list(object, "icons", [], &GameIcon.from_value/1),
         {:ok, error} <- ApiJson.optional_string(object, "error") do
      {:ok, %__MODULE__{icons: icons, error: error}}
    end
  end
end
