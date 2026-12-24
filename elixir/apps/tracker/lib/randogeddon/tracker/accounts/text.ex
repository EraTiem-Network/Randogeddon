defmodule Randogeddon.Tracker.Accounts.Text do
  @moduledoc """
  Lengths as the Kotlin tracker counts them: a `String`'s `length` is its UTF-16 code units (a character outside the
  Basic Multilingual Plane, an emoji, counts twice), and the limits of names, passwords, reasons and addresses are
  given in them.
  """

  @doc "The length of `text` in UTF-16 code units."
  @spec units(String.t()) :: non_neg_integer()
  def units(text) do
    case :unicode.characters_to_binary(text, :utf8, :utf16) do
      units when is_binary(units) -> div(byte_size(units), 2)
      _broken -> String.length(text)
    end
  end

  @doc "`text` cut to at most `most` UTF-16 code units (Kotlin's `take`; a character is not split)."
  @spec take(String.t(), non_neg_integer()) :: String.t()
  def take(text, most) do
    text
    |> String.codepoints()
    |> Enum.reduce_while({"", 0}, fn char, {taken, size} ->
      size = size + units(char)
      if size > most, do: {:halt, {taken, size}}, else: {:cont, {taken <> char, size}}
    end)
    |> elem(0)
  end

  @doc "`text`, someone's own (an uploaded file's name), for a log line: one line, at most 200 characters."
  @spec logged(String.t()) :: String.t()
  def logged(text), do: ~r/[[:cntrl:]]+/u |> Regex.replace(text, " ") |> take(200)
end
