defmodule Randogeddon.Gateway.GenerationLog do
  @moduledoc """
  One generation's log (Archipelago.kt's `GenerationLog`): what ran (Generate.py's command, its directory), then its
  output, numbered (`Randogeddon.Gateway.LogBuffer`, the last 20 000 lines); kept for an hour after its end
  (`old?/2`), for the panel to page through and download (`text/2`). A value: the generator keeps it.
  """

  alias Randogeddon.Gateway.LogBuffer

  @lines 20_000
  @kept 60 * 60_000

  @enforce_keys [:version, :lines, :started_at]
  defstruct [:version, :lines, :started_at, ended_at: nil]

  @type t :: %__MODULE__{
          version: String.t(),
          lines: LogBuffer.t(),
          started_at: integer(),
          ended_at: integer() | nil
        }

  @doc "A new log of a generation with Archipelago `version`, started now."
  @spec new(String.t()) :: t()
  def new(version) do
    %__MODULE__{version: version, lines: LogBuffer.new(@lines), started_at: System.system_time(:millisecond)}
  end

  @doc "`text` as its next line."
  @spec add(t(), String.t()) :: t()
  def add(%__MODULE__{} = log, text), do: %{log | lines: LogBuffer.add(log.lines, text)}

  @doc "Its generation ended now."
  @spec ended(t()) :: t()
  def ended(%__MODULE__{} = log), do: %{log | ended_at: System.system_time(:millisecond)}

  @doc "Whether it ended longer ago than it is kept, at `now` (epoch ms)."
  @spec old?(t(), integer()) :: boolean()
  def old?(%__MODULE__{ended_at: nil}, _now), do: false
  def old?(%__MODULE__{ended_at: ended_at}, now), do: now - ended_at > @kept

  @doc "All of it as one text, for a download: which session (`id`) and release, when, then the lines."
  @spec text(t(), String.t()) :: String.t()
  def text(%__MODULE__{} = log, id) do
    ended = if log.ended_at, do: ", ended #{instant(log.ended_at)}", else: ""

    IO.iodata_to_binary([
      "Randogeddon: generating session #{id} with Archipelago #{log.version}\n",
      "Started #{instant(log.started_at)}#{ended}\n\n",
      Enum.map(LogBuffer.all(log.lines), &[&1.text, "\n"])
    ])
  end

  defp instant(millis), do: millis |> DateTime.from_unix!(:millisecond) |> DateTime.to_iso8601()
end
