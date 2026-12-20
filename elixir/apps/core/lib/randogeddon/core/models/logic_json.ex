defmodule Randogeddon.Core.Models.LogicJson do
  @moduledoc """
  What the logic's models (`AvailableRequest`, `AvailableAnswer`, `BlockedRequest`, `BlockedCheck`, ...) read alike:
  a list's numbers as kotlinx.serialization takes an `Int` or a `Long` (strictly: no string, no `1.0`), and a
  `Map<Int, ...>`'s keys (written as strings) read back into numbers.
  """

  @int_limit Bitwise.bsl(1, 31)
  @long_limit Bitwise.bsl(1, 63)

  @doc "A value as an `Int`, for a list's items."
  @spec int(term()) :: {:ok, integer()} | {:error, String.t()}
  def int(value) when is_integer(value) and value >= -@int_limit and value < @int_limit, do: {:ok, value}
  def int(_value), do: {:error, "not a number"}

  @doc "A value as a `Long`, for a list's items."
  @spec long(term()) :: {:ok, integer()} | {:error, String.t()}
  def long(value) when is_integer(value) and value >= -@long_limit and value < @long_limit, do: {:ok, value}
  def long(_value), do: {:error, "not a number"}

  @doc "A list of `Long`s, for a list's or a map's items."
  @spec longs(term()) :: {:ok, [integer()]} | {:error, String.t()}
  def longs(values) when is_list(values), do: each(values, &long/1, [])
  def longs(_values), do: {:error, "not a list"}

  @doc "A list of `Int`s, for a list's or a map's items."
  @spec ints(term()) :: {:ok, [integer()]} | {:error, String.t()}
  def ints(values) when is_list(values), do: each(values, &int/1, [])
  def ints(_values), do: {:error, "not a list"}

  defp each([], _item, acc), do: {:ok, Enum.reverse(acc)}

  defp each([value | rest], item, acc) do
    case item.(value) do
      {:ok, read} -> each(rest, item, [read | acc])
      {:error, _} = error -> error
    end
  end

  @doc "A map read with string keys (`ApiJson.map/4`) with each key as an `Int`, as kotlinx.serialization reads one."
  @spec int_keys({:ok, %{optional(String.t()) => value}} | {:error, String.t()}, String.t()) ::
          {:ok, %{optional(integer()) => value}} | {:error, String.t()}
        when value: term()
  def int_keys({:ok, map}, key) do
    Enum.reduce_while(map, {:ok, %{}}, fn {name, value}, {:ok, acc} ->
      case int_key(name) do
        {:ok, number} -> {:cont, {:ok, Map.put(acc, number, value)}}
        :error -> {:halt, {:error, "#{key}: #{name} is not a number"}}
      end
    end)
  end

  def int_keys({:error, _} = error, _key), do: error

  @doc "A map key as an `Int` (its digits); `:error` for anything else."
  @spec int_key(String.t()) :: {:ok, integer()} | :error
  def int_key(name) do
    case Integer.parse(name) do
      {number, ""} -> if match?({:ok, _}, int(number)), do: {:ok, number}, else: :error
      _ -> :error
    end
  end

  @doc "A map with `Int` keys as kotlinx.serialization writes one: each key as a string."
  @spec string_keys(%{optional(integer()) => value}, (value -> term())) :: %{optional(String.t()) => term()}
        when value: term()
  def string_keys(map, write \\ & &1), do: Map.new(map, fn {key, value} -> {Integer.to_string(key), write.(value)} end)
end
