defmodule Randogeddon.Tracker.Spoiler.SeedSlots do
  @moduledoc """
  The slots of the seed, from the spoiler log's options part (Spoilers.kt's `seedSlots`): `Player <n>: <name>`, then
  `Game: <game>`. Pure functions.
  """

  alias Randogeddon.Tracker.Spoiler.Lines

  @typedoc "A slot of the seed as the spoiler log names it; `game`: `nil`, it doesn't say."
  @type slot :: %{number: non_neg_integer(), name: String.t(), game: String.t() | nil}

  @doc "The slots in the log's order (their numbers')."
  @spec read(Lines.t()) :: [slot()]
  def read(%Lines{} = lines) do
    # The slots read, the newest first, and whether the newest one's game is still to come
    {slots, _open} =
      Lines.reduce_while(lines, 0, {[], false}, fn line, _n, acc -> line |> String.trim_trailing() |> take(acc) end)

    slots |> Enum.uniq_by(& &1.number) |> Enum.reverse()
  end

  # The options part ends where the placements begin
  defp take(line, acc) when line in ["Locations:", "Playthrough:"], do: {:halt, acc}

  defp take(line, {slots, open} = acc) do
    case player(line) do
      {number, name} -> {:cont, {[%{number: number, name: name, game: nil} | slots], true}}
      nil when open -> {:cont, with_game(line, acc)}
      nil -> {:cont, acc}
    end
  end

  defp with_game(line, {[slot | rest], true} = acc) do
    case game(line) do
      nil -> acc
      game -> {[%{slot | game: game} | rest], false}
    end
  end

  @doc "The number and the name of a line that starts a slot's options, `Player <n>: <name>`; `nil`: it is another."
  @spec player(String.t()) :: {non_neg_integer(), String.t()} | nil
  def player(<<"Player ", digit, _rest::binary>> = line) when digit in ?0..?9 do
    "Player " <> rest = line

    case Integer.parse(rest) do
      {number, ": " <> name} when name != "" -> {number, String.trim(name)}
      _other -> nil
    end
  end

  def player(_line), do: nil

  # `Game:`, spaces, its name
  defp game("Game:" <> rest) do
    name = String.trim(rest)
    if name != "" and String.trim_leading(rest) != rest, do: name
  end

  defp game(_line), do: nil
end
