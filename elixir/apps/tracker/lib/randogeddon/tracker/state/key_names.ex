defmodule Randogeddon.Tracker.State.KeyNames do
  @moduledoc """
  How the keys of Lockageddon (and World Locks) are named on Randogeddon's pages (shared's KeyNames.kt): `Key to
  Alice`; a game may have its own word (The Wind Waker's `Boat`), with its plural. The same table is `KEY_WORDS` in
  `apworlds/lockageddon/__init__.py`: change both together.
  """

  @default {"Key", "Keys"}

  # Game name -> its own word, singular and plural
  @words %{"The Wind Waker" => {"Boat", "Boats"}}

  @doc "A game's word for a key, singular and plural."
  @spec word(String.t() | nil) :: {String.t(), String.t()}
  def word(game), do: Map.get(@words, game, @default)

  @doc "`names` as prose: `A`, `A and B`, `A, B and C`."
  @spec list([String.t()]) :: String.t()
  def list([]), do: ""
  def list([name]), do: name

  def list(names) do
    {first, [last]} = Enum.split(names, -1)
    Enum.join(first, ", ") <> " and " <> last
  end

  @doc """
  The name of a key that opens the slots `slots`, whose games are `games` (the same order); `number` is its place
  among its slots' keys (from 1) when they have several, `nil` when it is the only one: `Key to Alice` (`Key 2 to
  Alice`), `Keys to Alice and Bob`, `Key and Boat for Alice and Bob`.
  """
  @spec of([String.t()], [String.t() | nil], pos_integer() | nil) :: String.t()
  def of(slots, games, number \\ nil) do
    words = games |> Enum.map(&word/1) |> Enum.uniq()
    named(slots, words, number)
  end

  defp named(slots, words, number) when length(slots) <= 1 do
    {one, _many} = List.first(words, @default)
    "#{numbered(one, number)} to #{list(slots)}"
  end

  defp named(slots, [{_one, many}], number), do: "#{numbered(many, number)} to #{list(slots)}"

  defp named(slots, words, number) do
    "#{list(Enum.map(words, fn {one, _many} -> numbered(one, number) end))} for #{list(slots)}"
  end

  defp numbered(word, nil), do: word
  defp numbered(word, number), do: "#{word} #{number}"

  @doc "Whether `item_name` is a key as `of/3` names it (the web app shows these as keys)."
  @spec key?(String.t()) :: boolean()
  def key?(item_name), do: Regex.match?(name_pattern(), item_name)

  defp name_pattern do
    words =
      (Enum.flat_map(Map.values(@words), fn {one, many} -> [one, many] end) ++ Tuple.to_list(@default))
      |> Enum.uniq()
      |> Enum.map_join("|", &Regex.escape/1)

    one = "(?:#{words})(?: \\d+)?"
    Regex.compile!("^#{one}(?:(?:, | and )#{one})* (?:to|for) .")
  end
end
