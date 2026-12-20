defmodule Randogeddon.Core.Models.GenerateResult do
  @moduledoc """
  The answer of `POST /internal/sessions/{id}/generate` (shared's Sessions.kt `GenerateResult`, with Apworlds.kt's
  `Suspect`): the generated seed (now the session's), or why it failed: the last lines of Generate.py's output and the
  games that may be the cause; `stopped_after_minutes` when it took too long, `cancelled` when it was cancelled. Its
  samples: contract/gateway/generate_result*.json.
  """

  alias Randogeddon.Core.ApiJson

  defstruct seed_name: nil,
            seed_file: nil,
            slots: [],
            log: [],
            suspects: [],
            stopped_after_minutes: nil,
            cancelled: false

  @typedoc """
  A game that may be the cause of a failed generation, and why (shared's `Suspect`): its APWorld's file and the
  release it was copied from, where it has them.
  """
  @type suspect :: %{game: String.t(), reason: String.t(), apworld: String.t() | nil, from: String.t() | nil}

  @type t :: %__MODULE__{
          seed_name: String.t() | nil,
          seed_file: String.t() | nil,
          slots: [String.t()],
          log: [String.t()],
          suspects: [suspect()],
          stopped_after_minutes: integer() | nil,
          cancelled: boolean()
        }

  @doc "As `ApiJson` writes it: `nil` left out (in a suspect too), the defaults written."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = result) do
    ApiJson.encode_object(%{
      "seedName" => result.seed_name,
      "seedFile" => result.seed_file,
      "slots" => result.slots,
      "log" => result.log,
      "suspects" => Enum.map(result.suspects, &suspect_json/1),
      "stoppedAfterMinutes" => result.stopped_after_minutes,
      "cancelled" => result.cancelled
    })
  end

  defp suspect_json(suspect) do
    ApiJson.compact(%{
      "game" => suspect.game,
      "reason" => suspect.reason,
      "apworld" => suspect.apworld,
      "from" => suspect.from
    })
  end

  @doc "As `ApiJson` reads it: unknown keys ignored, the types strictly."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, seed_name} <- ApiJson.optional_string(object, "seedName"),
         {:ok, seed_file} <- ApiJson.optional_string(object, "seedFile"),
         {:ok, slots} <- ApiJson.list(object, "slots", [], &ApiJson.string_value/1),
         {:ok, log} <- ApiJson.list(object, "log", [], &ApiJson.string_value/1),
         {:ok, suspects} <- ApiJson.list(object, "suspects", [], &suspect/1),
         {:ok, stopped} <- ApiJson.optional_integer(object, "stoppedAfterMinutes"),
         {:ok, cancelled} <- ApiJson.boolean(object, "cancelled", false) do
      {:ok,
       %__MODULE__{
         seed_name: seed_name,
         seed_file: seed_file,
         slots: slots,
         log: log,
         suspects: suspects,
         stopped_after_minutes: stopped,
         cancelled: cancelled
       }}
    end
  end

  defp suspect(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, game} <- ApiJson.string(object, "game", :required),
         {:ok, reason} <- ApiJson.string(object, "reason", :required),
         {:ok, apworld} <- ApiJson.optional_string(object, "apworld"),
         {:ok, from} <- ApiJson.optional_string(object, "from") do
      {:ok, %{game: game, reason: reason, apworld: apworld, from: from}}
    end
  end
end
