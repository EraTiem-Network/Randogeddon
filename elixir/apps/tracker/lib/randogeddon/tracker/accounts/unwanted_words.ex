defmodule Randogeddon.Tracker.Accounts.UnwantedWords do
  @moduledoc """
  The words no user name and no session ID may contain (UnwantedWords.kt): swear words and slurs of 15 languages,
  from the tracker's `priv/unwanted-words.txt` (a copy of the Kotlin tracker's, made by `scripts/unwanted_words.py`;
  its sources and licence are in its head).

  A name is taken apart at `_`, `-`, digits and where a capital follows a small letter (`Dark_Lord`, `darkLord`), and
  read once more with digits as the letters they stand in for (`sh1t`). It is refused if a part, or the whole without
  its separators, is one of the words; or if a word stands inside it: one of 7 letters or more, or one marked `*`
  (shorter ones are inside too many ordinary words: Scunthorpe). A word marked `=` only counts as a whole part. Nobody
  is told which word it was.

  The list is read once, at its first use, and kept in `:persistent_term`.
  """

  @inside_from 7

  # A part of a name: a word in small letters (maybe with its capital), or capitals alone
  @part ~r/[A-Z]?[a-z]+|[A-Z]+(?![a-z])/
  @letters_only ~r/[A-Za-z]+/

  # Digits (and signs) written for letters
  @letters %{"0" => "o", "1" => "i", "3" => "e", "4" => "a", "5" => "s", "7" => "t", "8" => "b"}

  @doc "How many words there are (0: the list is missing from the build)."
  @spec size() :: non_neg_integer()
  def size, do: MapSet.size(elem(words(), 0))

  @doc "`text` (a name, a session ID) has one of the words."
  @spec hit?(String.t()) :: boolean()
  def hit?(text) do
    reads?(text) or reads?(text |> String.graphemes() |> Enum.map_join(&Map.get(@letters, &1, &1)))
  end

  defp reads?(text) do
    {whole, inside} = words()
    joined = text |> String.downcase() |> String.replace(~r/[^a-z0-9]/u, "")

    MapSet.member?(whole, joined) or (inside != nil and :binary.match(joined, inside) != :nomatch) or
      part?(@part, text, whole) or part?(@letters_only, text, whole)
  end

  # Its parts: by capitals (darkLord), and by what isn't a letter alone (DARK_LORD, or capitals that came of digits)
  defp part?(regex, text, whole) do
    regex |> Regex.scan(text) |> Enum.any?(fn [part] -> MapSet.member?(whole, String.downcase(part)) end)
  end

  # The words as a whole part, and the ones also inside a name as a compiled pattern (nil: none)
  defp words do
    case :persistent_term.get(__MODULE__, nil) do
      nil ->
        words = load()
        :persistent_term.put(__MODULE__, words)
        words

      words ->
        words
    end
  end

  defp load do
    lines =
      :tracker
      |> Application.app_dir("priv/unwanted-words.txt")
      |> read_lines()
      |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))

    whole = MapSet.new(lines, &String.replace(&1, ~r/\A[*=]+/, ""))

    inside =
      lines
      |> Enum.filter(&(String.starts_with?(&1, "*") or (not String.starts_with?(&1, "=") and inside_length?(&1))))
      |> Enum.map(&String.trim_leading(&1, "*"))

    {whole, if(inside == [], do: nil, else: :binary.compile_pattern(inside))}
  end

  defp read_lines(file) do
    case File.read(file) do
      {:ok, text} -> text |> String.split("\n") |> Enum.map(&String.trim/1)
      {:error, _reason} -> []
    end
  end

  defp inside_length?(word), do: String.length(word) >= @inside_from
end
