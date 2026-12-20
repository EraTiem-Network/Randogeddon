defmodule Randogeddon.Core.Models.GameIconUpload do
  @moduledoc """
  `POST /internal/gameicons` (shared's GameIcons.kt `GameIconUpload`): game `game`'s icon (an image, base64), new or
  replacing the one it has. Answered by `Randogeddon.Core.Models.GameIconResult`. Its sample:
  contract/gateway/game_icon_upload.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:game, :base64]
  defstruct [:game, :base64]

  @type t :: %__MODULE__{game: String.t(), base64: String.t()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = upload), do: ApiJson.encode_object(%{"game" => upload.game, "base64" => upload.base64})

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, base64} <- ApiJson.string(object, "base64", :required) do
      {:ok, %__MODULE__{game: game, base64: base64}}
    end
  end
end
