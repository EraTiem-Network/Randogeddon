defmodule Randogeddon.Core.Models.LogLines do
  @moduledoc """
  Lines of a log after an asked-for number (shared's GameServer.kt `LogLines` and `LogLine`): each with its number
  `n` (counting up from 1), when it was added (`ts`, epoch milliseconds) and its `text`; `last` is the number to ask
  with next time. A generation's log, a spoiler log's run, a game server's, a Minecraft server's. Its sample:
  contract/gateway/log_lines.json.
  """

  alias Randogeddon.Core.ApiJson

  @type line :: %{n: integer(), ts: integer(), text: String.t()}
  @type t :: %{lines: [line()], last: integer()}

  @doc "As `ApiJson` writes it."
  @spec to_json(t()) :: String.t()
  def to_json(lines), do: lines |> fields() |> ApiJson.encode_object()

  @doc "Its fields, for an object that holds it (`Randogeddon.Core.Models.MinecraftLogs`)."
  @spec fields(t()) :: ApiJson.object()
  def fields(%{lines: lines, last: last}) do
    %{"lines" => Enum.map(lines, &%{"n" => &1.n, "ts" => &1.ts, "text" => &1.text}), "last" => last}
  end

  @doc "As `ApiJson` reads it (`n`, `ts` and `last` are `Long`s)."
  @spec from_json(String.t()) :: {:ok, t()} | {:error, String.t()}
  def from_json(text) do
    with {:ok, object} <- ApiJson.decode_object(text), do: from_object(object)
  end

  @doc "From its JSON object, already read (`from_json/1`'s, or one in an object that holds it)."
  @spec from_object(term()) :: {:ok, t()} | {:error, String.t()}
  def from_object(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, lines} <- ApiJson.list(object, "lines", :required, &line/1),
         {:ok, last} <- ApiJson.integer(object, "last", :required, 64) do
      {:ok, %{lines: lines, last: last}}
    end
  end

  defp line(value) do
    with {:ok, object} <- ApiJson.object(value),
         {:ok, n} <- ApiJson.integer(object, "n", :required, 64),
         {:ok, ts} <- ApiJson.integer(object, "ts", :required, 64),
         {:ok, text} <- ApiJson.string(object, "text", :required) do
      {:ok, %{n: n, ts: ts, text: text}}
    end
  end
end
