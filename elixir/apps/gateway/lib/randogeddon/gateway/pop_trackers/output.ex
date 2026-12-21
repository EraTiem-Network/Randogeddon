defmodule Randogeddon.Gateway.PopTrackers.Output do
  @moduledoc """
  What a PopTracker wrote (PopTrackers.kt's `PopTrackerOutput`): how many lines and characters, how many of them our
  Lua's (`RG-STATE`, `RG-ITEMS`, `RG-TAB`), and the last `output_lines/0` of the others, each cut and without the run's
  key (`kept_line/2`). Only a failed run's is logged (`report/2`): a pack's own errors, PopTracker's own words on why
  it ended, without the whole output in the log. Characters are Unicode code points (Kotlin counted UTF-16 units: a
  character beyond the BMP is one here, two there).
  """

  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.PopTrackers.State

  # How many of the other lines are kept, and how long each is at most (characters)
  @output_lines 40
  @output_line_chars 300

  defstruct secret: "", ring: nil, kept: 0, lines: 0, chars: 0, states: 0, items: 0, tabs: 0

  @opaque t :: %__MODULE__{
            secret: String.t(),
            ring: :queue.queue(String.t()) | nil,
            kept: non_neg_integer(),
            lines: non_neg_integer(),
            chars: non_neg_integer(),
            states: non_neg_integer(),
            items: non_neg_integer(),
            tabs: non_neg_integer()
          }

  @doc "How many of a run's other lines are kept."
  @spec output_lines() :: pos_integer()
  def output_lines, do: @output_lines

  @doc "How long a kept line is at most (characters, before its `…`)."
  @spec output_line_chars() :: pos_integer()
  def output_line_chars, do: @output_line_chars

  @doc "Nothing written yet by the run whose key is `secret`."
  @spec new(String.t()) :: t()
  def new(secret), do: %__MODULE__{secret: secret, ring: :queue.new()}

  @doc "`output` with one line more (without its line break)."
  @spec add(t(), String.t()) :: t()
  def add(%__MODULE__{} = output, line) do
    output = %{output | lines: output.lines + 1, chars: output.chars + code_points(line) + 1}

    case State.kind(line) do
      :state -> %{output | states: output.states + 1}
      :items -> %{output | items: output.items + 1}
      :tab -> %{output | tabs: output.tabs + 1}
      :other -> keep(output, kept_line(line, output.secret))
    end
  end

  defp keep(%__MODULE__{kept: @output_lines} = output, line) do
    {_oldest, ring} = :queue.out(output.ring)
    %{output | ring: :queue.in(line, ring)}
  end

  defp keep(output, line), do: %{output | ring: :queue.in(line, output.ring), kept: output.kept + 1}

  @doc """
  The log's lines of it for the run `key` (`<session>/<slot>`): first what it wrote in all, then each kept line, oldest
  first, as `PopTracker for <key> wrote: <line>`.
  """
  @spec report(t(), String.t()) :: [String.t()]
  def report(%__MODULE__{} = output, key) do
    kept = :queue.to_list(output.ring)
    others = output.lines - output.states - output.items - output.tabs
    last = if kept == [], do: "", else: "; the last #{length(kept)} of those others:"

    head =
      "PopTracker for #{key} wrote #{output.lines} lines (#{output.chars} characters): #{output.states} RG-STATE, " <>
        "#{output.items} RG-ITEMS, #{output.tabs} RG-TAB, #{others} others" <> last

    [head | Enum.map(kept, &"PopTracker for #{key} wrote: #{&1}")]
  end

  @doc """
  `line` as a run's output keeps it: its first `output_line_chars/0` characters with the run's key (`secret`) as
  `***` wherever it starts within them (also where it runs past the cut), `…` where the line is longer, and each
  control character (an escape sequence's start among them) as `?`.
  """
  @spec kept_line(String.t(), String.t()) :: String.t()
  def kept_line(line, secret) do
    line = String.replace_invalid(line)
    secret_chars = code_points(secret)
    kept = line |> cut(secret, secret_chars, @output_line_chars, []) |> Enum.reverse() |> IO.iodata_to_binary()
    more = if longer?(line, @output_line_chars), do: "…", else: ""
    ConnectionLimits.without_controls(kept <> more, "?")
  end

  defp cut(text, _secret, _secret_chars, left, acc) when left <= 0 or text == "", do: acc

  defp cut(text, secret, secret_chars, left, acc) do
    if secret != "" and String.starts_with?(text, secret) do
      rest = binary_part(text, byte_size(secret), byte_size(text) - byte_size(secret))
      cut(rest, secret, secret_chars, left - secret_chars, ["***" | acc])
    else
      case text do
        <<c::utf8, rest::binary>> -> cut(rest, secret, secret_chars, left - 1, [<<c::utf8>> | acc])
        _broken -> acc
      end
    end
  end

  # Whether `text` has more than `n` code points
  defp longer?(text, 0), do: text != ""
  defp longer?(<<_c::utf8, rest::binary>>, n), do: longer?(rest, n - 1)
  defp longer?(_text, _n), do: false

  @doc "How many code points `text` has (its bytes less the UTF-8 continuation bytes: no walk through a long line)."
  @spec code_points(String.t()) :: non_neg_integer()
  def code_points(text) do
    continuations = for byte <- 0x80..0xBF, do: <<byte>>
    byte_size(text) - length(:binary.matches(text, continuations))
  end
end
