defmodule Randogeddon.Tracker.Cheats.KnownNames do
  @moduledoc """
  A list of names (a game's items, a slot's open locations) to look a cheat's value up in (Cheats.kt's `knownName`),
  read once for however many values: a cheat takes 500 at once, a game has thousands of names. Pure functions.
  """

  alias Randogeddon.Tracker.State.IdSet

  @enforce_keys [:names, :trimmed]
  defstruct [:names, :trimmed]

  @typedoc "The names, and the one name each trimmed form stands for (`:several`: more than one)."
  @type t :: %__MODULE__{names: IdSet.t(), trimmed: %{optional(String.t()) => String.t() | :several}}

  @doc "`names`, to look values up in."
  @spec new([String.t()]) :: t()
  def new(names) do
    known = IdSet.new(names)
    trimmed = Enum.reduce(names, %{}, fn name, seen -> Map.update(seen, String.trim(name), name, &one(&1, name)) end)
    %__MODULE__{names: known, trimmed: trimmed}
  end

  defp one(name, name), do: name
  defp one(_other, _name), do: :several

  @doc """
  The name that a cheat's `value` asks for, as the list has it: `value` itself where the list has it, else its trimmed
  form where the list has that, else the one name of the list whose trimmed form is the trimmed value (a game's name
  may end in a space, as Elden Ring's `"LL/RVV: Golden Seed - seedtree to SW "` does). `nil`, not known: no value or a
  blank one, none of these, or more than one name that trims to it.
  """
  @spec find(t(), String.t() | nil) :: String.t() | nil
  def find(_known, nil), do: nil

  def find(%__MODULE__{} = known, value) do
    trimmed = String.trim(value)

    cond do
      trimmed == "" -> nil
      IdSet.member?(known.names, value) -> value
      IdSet.member?(known.names, trimmed) -> trimmed
      true -> single(known.trimmed, trimmed)
    end
  end

  defp single(names, trimmed) do
    case names do
      %{^trimmed => name} when is_binary(name) -> name
      _none -> nil
    end
  end
end
