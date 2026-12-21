defmodule Randogeddon.Core.Models.SpoilerProgress do
  @moduledoc """
  A session's spoiler log as the gateway completes it after the seed (shared's GameServer.kt `SpoilerProgress`, in the
  session listing): `level` 1 the seed's (no playthrough), 2 with the playthrough, 3 complete; `running` the level
  worked out now (`nil`: waiting for its turn) with Generate.py's share of a core (`cpu`); `stopped` why it stays at
  `level`; `paused` while its run is held for a new session's generation. Its sample:
  contract/gateway/spoiler_progress.json.
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:level]
  defstruct [:level, running: nil, cpu: nil, stopped: nil, paused: false]

  @type t :: %__MODULE__{
          level: integer(),
          running: integer() | nil,
          cpu: integer() | nil,
          stopped: String.t() | nil,
          paused: boolean()
        }

  @doc "As `ApiJson` writes it: `nil` left out, `paused` always."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{} = progress), do: progress |> fields() |> ApiJson.encode_object()

  @doc "Its fields as an object, for the session listing that holds it."
  @spec fields(t()) :: ApiJson.object()
  def fields(%__MODULE__{} = progress) do
    ApiJson.compact(%{
      "level" => progress.level,
      "running" => progress.running,
      "cpu" => progress.cpu,
      "stopped" => progress.stopped,
      "paused" => progress.paused
    })
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_object(object)
  end

  @doc "From its JSON object, already read (one in the session listing that holds it)."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, level} <- ApiJson.integer(object, "level", :required),
         {:ok, running} <- ApiJson.optional_integer(object, "running"),
         {:ok, cpu} <- ApiJson.optional_integer(object, "cpu"),
         {:ok, stopped} <- ApiJson.optional_string(object, "stopped"),
         {:ok, paused} <- ApiJson.boolean(object, "paused", false) do
      {:ok, %__MODULE__{level: level, running: running, cpu: cpu, stopped: stopped, paused: paused}}
    end
  end
end
