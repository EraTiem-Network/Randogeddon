defmodule Randogeddon.Core.Models.GameIconIndex do
  @moduledoc """
  What a game icon's removal answers, and `index.json` of the folder that had them up to 0.26: every icon
  (`Randogeddon.Core.Models.GameIcon`), by game. Its sample: contract/tracker/game_icon_index.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.GameIcon

  defstruct icons: []

  @type t :: %__MODULE__{icons: [GameIcon.t()]}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{icons: icons}), do: ApiJson.encode_object(%{"icons" => Enum.map(icons, &GameIcon.to_map/1)})

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, icons} <- ApiJson.list(object, "icons", [], &GameIcon.from_value/1) do
      {:ok, %__MODULE__{icons: icons}}
    end
  end
end
