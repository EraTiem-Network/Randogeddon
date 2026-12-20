defmodule Randogeddon.Core.Models.MinecraftLogs do
  @moduledoc """
  The answer of `GET /internal/sessions/{id}/minecraft/log?since=` (shared's Minecraft.kt `MinecraftLogs`): each
  Minecraft Dig slot's server log, its lines numbered above `since`, by slot (`Randogeddon.Core.Models.LogLines`). Its
  sample: contract/gateway/minecraft_logs.json.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Models.LogLines

  defstruct logs: %{}

  @type t :: %__MODULE__{logs: %{optional(String.t()) => LogLines.t()}}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{logs: logs}) do
    ApiJson.encode_object(%{"logs" => Map.new(logs, fn {slot, lines} -> {slot, LogLines.fields(lines)} end)})
  end

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, logs} <- ApiJson.map(object, "logs", %{}, &LogLines.from_object/1) do
      {:ok, %__MODULE__{logs: logs}}
    end
  end
end
