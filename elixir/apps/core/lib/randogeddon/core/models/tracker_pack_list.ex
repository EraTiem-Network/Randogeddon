defmodule Randogeddon.Core.Models.TrackerPackList do
  @moduledoc """
  `GET /internal/trackerpacks` (and the answer of setting or deleting one): the tracker packs, the games a pack can be
  set to (those of the newest Archipelago release, `release`), and why there are none (`problem`) (shared's
  TrackerPacks.kt `TrackerPackList`). Its sample is in contract/gateway/tracker_pack_list.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.TrackerPackInfo

  defstruct packs: [], games: [], release: nil, problem: nil

  @type t :: %__MODULE__{
          packs: [TrackerPackInfo.t()],
          games: [String.t()],
          release: String.t() | nil,
          problem: String.t() | nil
        }

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = list) do
    ApiJson.encode_object(%{
      "packs" => Enum.map(list.packs, &TrackerPackInfo.to_map/1),
      "games" => list.games,
      "release" => list.release,
      "problem" => list.problem
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, packs} <- ApiJson.list(object, "packs", [], &TrackerPackInfo.from_map/1),
         {:ok, games} <- ApiJson.list(object, "games", [], &ApiJson.string_value/1),
         {:ok, release} <- ApiJson.optional_string(object, "release"),
         {:ok, problem} <- ApiJson.optional_string(object, "problem") do
      {:ok, %__MODULE__{packs: packs, games: games, release: release, problem: problem}}
    end
  end
end
