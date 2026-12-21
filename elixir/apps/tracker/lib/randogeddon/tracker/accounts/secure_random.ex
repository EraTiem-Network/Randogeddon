defmodule Randogeddon.Tracker.Accounts.SecureRandom do
  @moduledoc """
  Picks by the system's strong random source (`:crypto`), as Kotlin's `secureRandom` (util/Crypto.kt) does it: a
  number below a bound without the modulo's bias, a character of a text, a list shuffled.
  """

  import Bitwise

  @doc "A random integer from 0 to `bound - 1`."
  @spec int(pos_integer()) :: non_neg_integer()
  def int(bound) when bound > 0 do
    # 32 random bits; above the last whole multiple of bound is drawn again (no bias)
    <<value::unsigned-32>> = :crypto.strong_rand_bytes(4)
    limit = (1 <<< 32) - rem(1 <<< 32, bound)
    if value < limit, do: rem(value, bound), else: int(bound)
  end

  @doc "A random character (grapheme) of `text`."
  @spec pick(String.t()) :: String.t()
  def pick(text) do
    characters = String.graphemes(text)
    Enum.fetch!(characters, int(length(characters)))
  end

  @doc "`list` in a random order (Fisher-Yates)."
  @spec shuffle([value]) :: [value] when value: term()
  def shuffle(list) do
    tuple = List.to_tuple(list)

    (tuple_size(tuple) - 1)..1//-1
    |> Enum.reduce(tuple, fn last, shuffled ->
      other = int(last + 1)
      shuffled |> put_elem(last, elem(shuffled, other)) |> put_elem(other, elem(shuffled, last))
    end)
    |> Tuple.to_list()
  end
end
