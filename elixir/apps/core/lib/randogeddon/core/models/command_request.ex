defmodule Randogeddon.Core.Models.CommandRequest do
  @moduledoc """
  `POST /internal/sessions/{id}/server/command`: a line for a game server's console, e.g. `/players` (shared's
  GameServer.kt `CommandRequest`).
  """

  alias Randogeddon.Core.ApiJson

  @enforce_keys [:line]
  defstruct [:line]

  @type t :: %__MODULE__{line: String.t()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(%__MODULE__{line: line}), do: ApiJson.encode_object(%{"line" => line})

  @doc "As `ApiJson` reads it."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text),
         {:ok, line} <- ApiJson.string(object, "line", :required) do
      {:ok, %__MODULE__{line: line}}
    end
  end
end
