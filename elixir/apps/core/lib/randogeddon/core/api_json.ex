defmodule Randogeddon.Core.ApiJson do
  @moduledoc """
  The JSON format of shared's `ApiJson` (shared/src/commonMain/.../Api.kt), which the Kotlin tracker reads the
  gateway's answers with: the Kotlin properties' names (camelCase) exactly, a `nil` left out (`explicitNulls = false`),
  defaults written (`encodeDefaults = true`), unknown keys ignored when reading (`ignoreUnknownKeys = true`). Types are
  taken strictly, as kotlinx.serialization does: no `"1"` for a number, no `null` for what isn't nullable.

  Each model writes its own fields (in its `to_json/1`) and reads them with the helpers here. Elixir's own `JSON`.
  """

  @type object :: %{optional(String.t()) => term()}

  @doc "An object without its `nil` values, compact, as kotlinx.serialization writes it."
  @spec encode_object(object()) :: String.t()
  def encode_object(fields) when is_map(fields) do
    fields |> Map.reject(fn {_key, value} -> is_nil(value) end) |> JSON.encode!()
  end

  @doc "Any other value (a list of strings) as JSON, compact."
  @spec encode(term()) :: String.t()
  def encode(value), do: JSON.encode!(value)

  @doc "`text` as JSON, whatever it is."
  @spec decode(String.t()) :: {:ok, term()} | {:error, String.t()}
  def decode(text) when is_binary(text) do
    case JSON.decode(text) do
      {:ok, value} -> {:ok, value}
      {:error, _reason} -> {:error, "Not JSON"}
    end
  end

  @doc "`text` as a JSON object."
  @spec decode_object(String.t()) :: {:ok, object()} | {:error, String.t()}
  def decode_object(text) do
    case decode(text) do
      {:ok, object} when is_map(object) -> {:ok, object}
      {:ok, _other} -> {:error, "Not a JSON object"}
      error -> error
    end
  end

  @doc "A string the model can't be without: `null` counts as missing (`explicitNulls = false`)."
  @spec required_string(object(), String.t()) :: {:ok, String.t()} | {:error, String.t()}
  def required_string(object, key) do
    case Map.fetch(object, key) do
      {:ok, value} when is_binary(value) -> {:ok, value}
      {:ok, nil} -> {:error, "#{key}: missing"}
      {:ok, _value} -> {:error, "#{key}: not a string"}
      :error -> {:error, "#{key}: missing"}
    end
  end

  @doc "A nullable string: missing or `null` is `nil`."
  @spec optional_string(object(), String.t()) :: {:ok, String.t() | nil} | {:error, String.t()}
  def optional_string(object, key) do
    case Map.get(object, key) do
      value when is_binary(value) or is_nil(value) -> {:ok, value}
      _value -> {:error, "#{key}: not a string"}
    end
  end

  @doc "A `Map<String, String>` with a default: missing is `default`, `null` isn't one."
  @spec string_map(object(), String.t(), %{optional(String.t()) => String.t()}) ::
          {:ok, %{optional(String.t()) => String.t()}} | {:error, String.t()}
  def string_map(object, key, default) do
    case Map.fetch(object, key) do
      {:ok, value} when is_map(value) ->
        if all_strings?(value) do
          {:ok, value}
        else
          {:error, "#{key}: not an object of strings"}
        end

      {:ok, _value} ->
        {:error, "#{key}: not an object"}

      :error ->
        {:ok, default}
    end
  end

  defp all_strings?(map), do: Enum.all?(map, fn {_name, text} -> is_binary(text) end)

  @doc "A `List<String>`."
  @spec string_list(term(), String.t()) :: {:ok, [String.t()]} | {:error, String.t()}
  def string_list(value, what) do
    if is_list(value) and Enum.all?(value, &is_binary/1) do
      {:ok, value}
    else
      {:error, "#{what}: not a list of strings"}
    end
  end

  @doc "An object's fields without its `nil` values: a nested object as kotlinx.serialization writes it."
  @spec compact(object()) :: object()
  def compact(fields) when is_map(fields), do: Map.reject(fields, fn {_key, value} -> is_nil(value) end)

  @doc """
  A string with a default: missing is `default` (`:required`: an error); `null` isn't one, as for any property that
  isn't nullable.
  """
  @spec string(object(), String.t(), String.t() | :required) :: {:ok, String.t()} | {:error, String.t()}
  def string(object, key, default) do
    case fetch(object, key, default) do
      {:ok, value} when is_binary(value) -> {:ok, value}
      {:ok, _value} -> {:error, "#{key}: not a string"}
      error -> error
    end
  end

  @doc "A `Boolean` with a default (`:required`: none)."
  @spec boolean(object(), String.t(), boolean() | :required) :: {:ok, boolean()} | {:error, String.t()}
  def boolean(object, key, default) do
    case fetch(object, key, default) do
      {:ok, value} when is_boolean(value) -> {:ok, value}
      {:ok, _value} -> {:error, "#{key}: not a boolean"}
      error -> error
    end
  end

  @doc """
  A whole number that fits into `bits` signed bits (an `Int`: 32, a `Long`: 64), with a default (`:required`: none).
  `1.0` is no `Int` for kotlinx.serialization either.
  """
  @spec integer(object(), String.t(), integer() | :required, 32 | 64) :: {:ok, integer()} | {:error, String.t()}
  def integer(object, key, default, bits \\ 32) do
    case fetch(object, key, default) do
      {:ok, value} -> integer_value(value, key, bits)
      error -> error
    end
  end

  @doc "A nullable whole number (`Int?`, `Long?`): missing or `null` is `nil`."
  @spec optional_integer(object(), String.t(), 32 | 64) :: {:ok, integer() | nil} | {:error, String.t()}
  def optional_integer(object, key, bits \\ 32) do
    case Map.get(object, key) do
      nil -> {:ok, nil}
      value -> integer_value(value, key, bits)
    end
  end

  defp integer_value(value, key, bits) do
    limit = Bitwise.bsl(1, bits - 1)

    if is_integer(value) and value >= -limit and value < limit do
      {:ok, value}
    else
      {:error, "#{key}: not a number"}
    end
  end

  @doc """
  A list with a default (`:required`: none), each of its values read by `item` (`{:ok, value}` or `{:error, why}`).
  """
  @spec list(object(), String.t(), [value] | :required, (term() -> {:ok, value} | {:error, String.t()})) ::
          {:ok, [value]} | {:error, String.t()}
        when value: term()
  def list(object, key, default, item) do
    case fetch(object, key, default) do
      {:ok, values} when is_list(values) -> each(values, key, item, [])
      {:ok, _value} -> {:error, "#{key}: not a list"}
      error -> error
    end
  end

  defp each([], _key, _item, acc), do: {:ok, Enum.reverse(acc)}

  defp each([value | rest], key, item, acc) do
    case item.(value) do
      {:ok, read} -> each(rest, key, item, [read | acc])
      {:error, why} -> {:error, "#{key}: #{why}"}
    end
  end

  @doc "A `Map<String, …>` with a default, each of its values read by `item`."
  @spec map(object(), String.t(), %{optional(String.t()) => value}, (term() -> {:ok, value} | {:error, String.t()})) ::
          {:ok, %{optional(String.t()) => value}} | {:error, String.t()}
        when value: term()
  def map(object, key, default, item) do
    case fetch(object, key, default) do
      {:ok, values} when is_map(values) ->
        with {:ok, read} <- each(Map.to_list(values), key, &map_entry(&1, item), []), do: {:ok, Map.new(read)}

      {:ok, _value} ->
        {:error, "#{key}: not an object"}

      error ->
        error
    end
  end

  defp map_entry({name, value}, item) do
    with {:ok, read} <- item.(value), do: {:ok, {name, read}}
  end

  @doc "A value as an object, for a list's items: `{:error, ...}` for anything else."
  @spec object(term()) :: {:ok, object()} | {:error, String.t()}
  def object(value) when is_map(value), do: {:ok, value}
  def object(_value), do: {:error, "not an object"}

  @doc "A value as a string, for a list's items."
  @spec string_value(term()) :: {:ok, String.t()} | {:error, String.t()}
  def string_value(value) when is_binary(value), do: {:ok, value}
  def string_value(_value), do: {:error, "not a string"}

  # A property's value; missing: its default, or an error without one
  defp fetch(object, key, default) do
    case Map.fetch(object, key) do
      {:ok, value} -> {:ok, value}
      :error when default == :required -> {:error, "#{key}: missing"}
      :error -> {:ok, default}
    end
  end
end
