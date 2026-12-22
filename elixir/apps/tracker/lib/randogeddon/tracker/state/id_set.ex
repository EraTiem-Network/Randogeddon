defmodule Randogeddon.Tracker.State.IdSet do
  @moduledoc """
  A set of IDs (locations, slots, names) as a map to `true`: what the session's state keeps in Kotlin's sets, without
  `MapSet` (an opaque type Dialyzer won't mix with others). Listed in their order (`to_list/1`).
  """

  @type t :: %{optional(term()) => true}

  @doc "A set of `values`."
  @spec new(Enumerable.t()) :: t()
  def new(values \\ []), do: Map.new(values, &{&1, true})

  @doc "`set` with `value`."
  @spec put(t(), term()) :: t()
  def put(set, value), do: Map.put(set, value, true)

  @doc "`set` with every one of `values`."
  @spec union(t(), Enumerable.t()) :: t()
  def union(set, values), do: Enum.reduce(values, set, &put(&2, &1))

  @doc "`set` without `value`."
  @spec delete(t(), term()) :: t()
  def delete(set, value), do: Map.delete(set, value)

  @doc "`set` without any of `values`."
  @spec drop(t(), Enumerable.t()) :: t()
  def drop(set, values), do: Map.drop(set, Enum.to_list(values))

  @doc "Whether `value` is in `set`."
  @spec member?(t(), term()) :: boolean()
  def member?(set, value), do: Map.has_key?(set, value)

  @doc "The values of `set`, sorted."
  @spec to_list(t()) :: [term()]
  def to_list(set), do: set |> Map.keys() |> Enum.sort()

  @doc "How many values `set` has."
  @spec size(t()) :: non_neg_integer()
  def size(set), do: map_size(set)
end
