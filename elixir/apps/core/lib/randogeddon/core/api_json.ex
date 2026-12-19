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
end
