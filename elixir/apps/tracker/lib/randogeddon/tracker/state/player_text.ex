defmodule Randogeddon.Tracker.State.PlayerText do
  @moduledoc """
  A text a player wrote (a chat line, an alias, what their client says of a death or a trap) as the feed shows it
  (PlayerText.kt): one line (line breaks become a space), without control or direction-changing characters, so it
  can't look like another line or like another slot's words; trimmed and cut. Lengths count as Kotlin's do: in UTF-16
  units, a character outside the BMP (an emoji) counts two and is never cut in half.
  """

  # The Arabic letter mark, the left-to-right and right-to-left marks, the embeddings and overrides, the isolates
  @directions [0x061C, 0x200E, 0x200F] ++ Enum.to_list(0x202A..0x202E) ++ Enum.to_list(0x2066..0x2069)

  # A line break (or tab, or another separator of lines): a space
  @line_breaks [?\n, ?\r, ?\t, 0x0B, 0x0C, 0x85, 0x2028, 0x2029]

  @bmp 0x10000

  @doc "`text` as the feed shows it, cut to `max` characters; `nil`: nothing is left."
  @spec player_text(String.t(), non_neg_integer()) :: String.t() | nil
  def player_text(text, max) when is_binary(text) do
    line =
      text
      |> String.codepoints()
      |> take_line(max, [], 0)
      |> Enum.reverse()
      |> Enum.join()
      |> String.trim_trailing()
      |> take(max)
      |> String.trim_trailing()

    if line == "", do: nil, else: line
  end

  @doc "Whether `text` has a character `player_text/2` takes out or turns into a space."
  @spec unsafe_text?(String.t()) :: boolean()
  def unsafe_text?(text) do
    text |> String.to_charlist() |> Enum.any?(&(control?(&1) or direction?(&1) or line_break?(&1)))
  end

  @doc "Whether `char` (a code point) is an ISO control character (Kotlin's `isISOControl`)."
  @spec control?(non_neg_integer()) :: boolean()
  def control?(char), do: char <= 0x1F or (char >= 0x7F and char <= 0x9F)

  @doc "`text` without its ISO control characters (Cheats.kt's `consoleText`)."
  @spec without_controls(String.t()) :: String.t()
  def without_controls(text) do
    text |> String.to_charlist() |> Enum.reject(&control?/1) |> List.to_string()
  end

  @doc "How long `text` is for Kotlin (UTF-16 units)."
  @spec length16(String.t()) :: non_neg_integer()
  def length16(text), do: text |> String.to_charlist() |> Enum.reduce(0, &(&2 + units(&1)))

  # The characters shown, newest first, until there are more than `max` of them (in UTF-16 units)
  defp take_line([], _max, acc, _length), do: acc
  defp take_line(_chars, max, acc, length) when length > max, do: acc

  defp take_line([char | rest], max, acc, length) do
    <<point::utf8>> = char

    cond do
      point in @line_breaks -> take_line(rest, max, space(acc), length + space_units(acc))
      control?(point) or direction?(point) -> take_line(rest, max, acc, length)
      acc == [] and whitespace?(char) -> take_line(rest, max, acc, length)
      true -> take_line(rest, max, [char | acc], length + units(point))
    end
  end

  # A space for a line break, unless there is nothing yet or a space already
  defp space([]), do: []
  defp space([" " | _rest] = acc), do: acc
  defp space(acc), do: [" " | acc]

  defp space_units([]), do: 0
  defp space_units([" " | _rest]), do: 0
  defp space_units(_acc), do: 1

  defp direction?(point), do: point in @directions

  defp line_break?(point), do: point in @line_breaks

  defp whitespace?(char), do: String.trim(char) == ""

  defp units(point) when point >= @bmp, do: 2
  defp units(_point), do: 1

  # The first `max` UTF-16 units of `text`; a character outside the BMP that doesn't fit whole is left out
  defp take(text, max) do
    text
    |> String.to_charlist()
    |> Enum.reduce_while({[], 0}, fn point, {acc, length} ->
      next = length + units(point)
      if next > max, do: {:halt, {acc, length}}, else: {:cont, {[point | acc], next}}
    end)
    |> elem(0)
    |> Enum.reverse()
    |> List.to_string()
  end
end
