defmodule Randogeddon.Tracker.Accounts.PasswordRules do
  @moduledoc """
  What a new password needs (shared Accounts.kt's `PasswordRules`): its length, and with the account's name or address
  given, that it isn't an obvious one (`obvious/3`). No character types are asked for: a long phrase of unrelated
  words, or a password manager's, passes. Only new passwords are checked, never the ones accounts have.
  """

  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Text

  @min_length 12
  @max_length 256

  # The shortest part of a name or address a password must not contain: shorter ones are in many words
  @min_own_part 4

  # The longest unit a password may not be made of, repeated throughout (abcabcabcabc)
  @max_repeated_unit 4

  # The orders a run follows, each read round from its end to its start; the keyboards' letter rows one after the other
  @runs [
    "0123456789",
    "abcdefghijklmnopqrstuvwxyz",
    "qwertyuiopasdfghjklzxcvbnm",
    "qwertzuiopasdfghjklyxcvbnm"
  ]

  # What the usual swaps stand for (1 either i or l)
  @swaps %{"@" => "a", "4" => "a", "0" => "o", "3" => "e", "$" => "s", "5" => "s", "7" => "t", "!" => "i"}

  # The words of the most common passwords, in English and German, and this project's and Archipelago's names
  @common_words ~w(
    password passwort passwd pass kennwort welcome willkommen letmein admin administrator root login user master secret
    geheim hello hallo iloveyou ichliebedich love liebe monkey dragon football fussball baseball soccer sunshine
    princess prinzessin shadow superman batman trustno freedom whatever starwars pokemon minecraft computer internet
    michael jennifer jordan charlie thomas daniel andreas stefan sommer summer winter spring autumn herbst schatz
    schatzi hase mausi killer ninja mustang hunter buster test testing guest gast default changeme access zugang server
    system qwerty qwertz asdf abc randogeddon archipelago eratiem multiworld randomizer apworld zelda mario pikachu
    cheese banana chocolate cookie flower blume sonne sonnenschein deutschland germany berlin hamburg bayern schalke
    borussia dortmund lol omg hockey gaming gamer player spieler
  )

  @doc "The shortest password."
  @spec min_length() :: pos_integer()
  def min_length, do: @min_length

  @doc "The longest password."
  @spec max_length() :: pos_integer()
  def max_length, do: @max_length

  @doc "The common words an obvious password is made of."
  @spec common_words() :: [String.t()]
  def common_words, do: @common_words

  @doc """
  What's wrong with `password`; `nil`: nothing. Without `name` and `email` only its length (the pages' own check);
  with either, where a password is set (the sign-up, the settings, a reset), also `obvious/3` for that account.
  """
  @spec problem(String.t(), String.t() | nil, String.t() | nil) :: Refusal.t() | nil
  def problem(password, name \\ nil, email \\ nil) do
    cond do
      Text.units(password) < @min_length -> Refusal.of(:password_too_short)
      Text.units(password) > @max_length -> Refusal.of(:password_too_long)
      name == nil and email == nil -> nil
      true -> obvious(password, name, email)
    end
  end

  @doc """
  Why `password` is obvious for the account `name` with `email`, compared without regard to case; `nil`: it isn't.
  `password_has_name`: it contains the name, or the address's part before the `@`, of at least 4 characters.
  `password_too_simple`: one unit of up to 4 characters repeated throughout; or a run throughout, ascending or
  descending, of digits, of letters, or along a keyboard (QWERTY or QWERTZ), also past the end round to the start; or
  one of the common words (or itself again), with nothing but digits, symbols and spaces around and between, read after
  undoing the usual swaps (`@` a, `0` o, `1` i or l, `3` e, `$` s). A common word among other words passes.
  """
  @spec obvious(String.t(), String.t() | nil, String.t() | nil) :: Refusal.t() | nil
  def obvious(password, name, email) do
    lower = String.downcase(password)

    cond do
      Enum.any?(own_parts(name, email), &String.contains?(lower, &1)) -> Refusal.of(:password_has_name)
      repeated?(lower) or run?(lower) or common_word?(lower) -> Refusal.of(:password_too_simple)
      true -> nil
    end
  end

  defp own_parts(name, email) do
    local = if email, do: email |> String.trim() |> before_last_at()

    [name && String.trim(name), local]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&String.downcase/1)
    |> Enum.filter(&(Text.units(&1) >= @min_own_part))
  end

  defp before_last_at(address) do
    case :binary.matches(address, "@") do
      [] -> address
      matches -> binary_part(address, 0, matches |> List.last() |> elem(0))
    end
  end

  # One unit of up to 4 characters, repeated throughout (the last time perhaps cut short)
  defp repeated?(text) do
    chars = String.codepoints(text)
    size = length(chars)

    Enum.any?(1..@max_repeated_unit, fn unit -> size > unit and repeats?(chars, Enum.take(chars, unit)) end)
  end

  defp repeats?(chars, unit_chars) do
    unit = length(unit_chars)
    chars |> Enum.with_index() |> Enum.all?(fn {char, at} -> char == Enum.at(unit_chars, rem(at, unit)) end)
  end

  # Every character is the one before it, or the one after it, of one of the runs throughout
  defp run?(text) do
    chars = String.codepoints(text)
    Enum.any?(@runs, &along?(chars, &1))
  end

  defp along?(chars, order) do
    places = Enum.map(chars, fn char -> order |> String.graphemes() |> Enum.find_index(&(&1 == char)) end)
    size = String.length(order)

    Enum.all?(places, &(&1 != nil)) and
      Enum.any?([1, size - 1], fn step ->
        places
        |> Enum.chunk_every(2, 1, :discard)
        |> Enum.all?(fn [before, place] -> place == rem(before + step, size) end)
      end)
  end

  # A common word (or itself again) with nothing but digits, symbols and spaces around and between: read with the
  # leading and trailing ones taken away first, then the swaps undone, and the other way round
  defp common_word?(text) do
    readings = unswapped(trim_non_letters(text)) ++ Enum.map(unswapped(text), &trim_non_letters/1)

    Enum.any?(readings, fn reading ->
      words = ~r/\p{L}+/u |> Regex.scan(reading) |> List.flatten()
      words != [] and Enum.any?(@common_words, fn word -> Enum.all?(words, &repeat_of?(&1, word)) end)
    end)
  end

  defp trim_non_letters(text), do: String.replace(text, ~r/\A\P{L}+|\P{L}+\z/u, "")

  # The text with the swaps undone, each way of reading 1 (i, l)
  defp unswapped(text) do
    Enum.map(["i", "l"], fn one ->
      text |> String.codepoints() |> Enum.map_join(&unswap(&1, one))
    end)
  end

  defp unswap("1", one), do: one
  defp unswap(char, _one), do: Map.get(@swaps, char, char)

  defp repeat_of?(text, word) do
    size = String.length(text)
    rem(size, String.length(word)) == 0 and text == String.duplicate(word, div(size, String.length(word)))
  end
end
