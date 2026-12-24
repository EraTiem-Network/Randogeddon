defmodule Randogeddon.Tracker.Spoiler.SlotNames do
  @moduledoc """
  The seed's slots, told apart in the spoiler log's lines: it names a slot in brackets behind what is its, and a
  location's or a slot's own name may have brackets too, so what a bracket holds is looked up among the slots' names,
  the longest first (Spoilers.kt's `slots.sortedByDescending { it.length }`). Each name has its rank in that order;
  a line is read once whatever the number of slots. Pure functions.
  """

  alias Randogeddon.Tracker.State.PlayerText

  @enforce_keys [:names, :ranks]
  defstruct [:names, :ranks]

  @typedoc "The names by their rank (a tuple), and each name's rank."
  @type t :: %__MODULE__{names: tuple(), ranks: %{optional(String.t()) => non_neg_integer()}}

  @doc "`names`, each once, the longest first."
  @spec new([String.t()]) :: t()
  def new(names) do
    names = names |> Enum.uniq() |> Enum.sort_by(&PlayerText.length16/1, :desc)
    %__MODULE__{names: List.to_tuple(names), ranks: names |> Enum.with_index() |> Map.new()}
  end

  @doc "The name of rank `rank`."
  @spec name(t(), non_neg_integer()) :: String.t()
  def name(%__MODULE__{names: names}, rank), do: elem(names, rank)

  @doc """
  The slot `text` names with something behind it, ` (<slot>): `: its rank and where its bracket opens; the longest name
  of all that are there, its first place. `nil`: none of the slots.
  """
  @spec inside(t(), String.t()) :: {non_neg_integer(), non_neg_integer()} | nil
  def inside(%__MODULE__{ranks: ranks}, text) do
    closes = :binary.matches(text, "): ")

    found =
      for {open, _size} <- :binary.matches(text, " ("),
          {close, _size} <- closes,
          close >= open + 2,
          rank = Map.get(ranks, binary_part(text, open + 2, close - open - 2)),
          do: {rank, open}

    Enum.min(found, fn -> nil end)
  end

  @doc "The slot `text` ends with, ` (<slot>)`: its rank and where its bracket opens. `nil`: none of the slots."
  @spec at_end(t(), String.t()) :: {non_neg_integer(), non_neg_integer()} | nil
  def at_end(%__MODULE__{ranks: ranks}, text) do
    # The first bracket that holds a slot's name holds the longest one
    if String.ends_with?(text, ")"),
      do: text |> :binary.matches(" (") |> Enum.find_value(&held(ranks, text, &1))
  end

  # The rank of the slot between the bracket at `open` and the text's last character
  defp held(ranks, text, {open, _size}) do
    case ranks[binary_part(text, open + 2, byte_size(text) - open - 3)] do
      nil -> nil
      rank -> {rank, open}
    end
  end
end
