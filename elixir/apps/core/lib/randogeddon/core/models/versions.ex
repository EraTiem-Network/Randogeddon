defmodule Randogeddon.Core.Models.Versions do
  @moduledoc """
  `GET /internal/versions`: the Archipelago releases, newest first (a `List<String>` in the tracker's
  GameServerClient.kt). Its sample: contract/gateway/versions.json.
  """

  alias Randogeddon.Core.ApiJson

  @type t :: [String.t()]

  @doc "As `ApiJson` writes a `List<String>`."
  @spec to_json(t()) :: String.t()
  def to_json(versions) when is_list(versions), do: ApiJson.encode(versions)

  @doc "As `ApiJson` reads a `List<String>`: nothing else."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, value} <- ApiJson.decode(text) do
      ApiJson.string_list(value, "versions")
    end
  end
end
