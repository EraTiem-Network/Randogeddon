defmodule Randogeddon.Core.Models.GameIconRemoval do
  @moduledoc """
  `POST /internal/gameicons/remove` (shared's GameIcons.kt `GameIconRemoval`): game `game`'s icon goes. Answered by
  `Randogeddon.Core.Models.GameIconIndex`. Its sample: contract/gateway/game_icon_removal.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:game]
  defstruct [:game]

  @type t :: %__MODULE__{game: String.t()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{game: game}), do: ApiJson.encode_object(%{"game" => game})

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, game} <- ApiJson.string(object, "game", :required) do
      {:ok, %__MODULE__{game: game}}
    end
  end
end
