defmodule Randogeddon.Core.Models.GenerationProgress do
  @moduledoc """
  `GET /internal/sessions/{id}/progress`: how far a session's generation is (shared's Sessions.kt
  `GenerationProgress`): its `stage` (a `GenerationStage`'s name, as kotlinx.serialization writes an enum without
  `@SerialName`), about `percent` in all, and `cpu`, Generate.py's share of one core since it was asked last (`nil`:
  no process right now). Its sample: contract/gateway/generation_progress.json.
  """

  alias Randogeddon.Core.ApiJson

  @stages ~w(CHECKING WAITING STARTING CREATING ITEMS RULES PLANDO PREFILL FILLING BALANCING PREOUTPUT OUTPUT
             PLAYTHROUGH ARCHIVE DONE SAVING SERVER)

  @enforce_keys [:stage, :percent]
  defstruct [:stage, :percent, cpu: nil]

  @type t :: %__MODULE__{stage: String.t(), percent: integer(), cpu: integer() | nil}

  @doc "The stages, in their order (`GenerationStage`)."
  @spec stages() :: [String.t()]
  def stages, do: @stages

  @doc "As `ApiJson` writes it: `cpu` left out when `nil`."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = progress) do
    ApiJson.encode_object(%{"stage" => progress.stage, "percent" => progress.percent, "cpu" => progress.cpu})
  end

  @doc "As `ApiJson` reads it: only a stage there is."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, stage} <- ApiJson.string(object, "stage", :required),
         true <- stage in @stages or {:error, "stage: not a stage"},
         {:ok, percent} <- ApiJson.integer(object, "percent", :required),
         {:ok, cpu} <- ApiJson.optional_integer(object, "cpu") do
      {:ok, %__MODULE__{stage: stage, percent: percent, cpu: cpu}}
    end
  end
end
