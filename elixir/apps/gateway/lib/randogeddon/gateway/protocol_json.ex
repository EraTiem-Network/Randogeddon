defmodule Randogeddon.Gateway.ProtocolJson do
  @moduledoc """
  The Archipelago protocol's JSON as the relay reads and writes it (kotlinx.serialization's `JsonElement` in
  ConnectCheck.kt and KeptRoom.kt): parsed completely and strictly, and written back as it came, but for what the
  gateway changes. Elixir's maps keep no order and its floats no spelling, so a frame is held here as

    * an object: `{:object, [{key, value}, ...]}`, its keys in the order they came; of a key given twice the last
      value counts, at the place of the first (as Python's `json.loads` reads it, and kotlinx's `LinkedHashMap`)
    * a number: `{:number, text}`, as it was written (`1763577600.1234567` stays that; a number the gateway makes
      itself may also be an Elixir integer or float)
    * an array: a list; a string: a binary; `true`, `false`; `null`: `nil`

  Elixir's own `JSON.decode/1` would keep the first of duplicate keys: MultiServer would read another password than
  the gateway checked.
  """

  @typedoc "A JSON value as read here."
  @type value :: object() | [value()] | String.t() | number_text() | number() | boolean() | nil

  @typedoc "An object, its keys in their order."
  @type object :: {:object, [{String.t(), value()}]}

  @typedoc "A number as it was written."
  @type number_text :: {:number, String.t()}

  @doc "`text` parsed completely (nothing but whitespace after the value); `:error` for anything that isn't JSON."
  @spec decode(String.t()) :: {:ok, value()} | :error
  def decode(text) when is_binary(text) do
    case JSON.decode(text, :ok, decoders()) do
      {value, :ok, rest} -> if blank?(rest), do: {:ok, spelled(value, numbers(text))}, else: :error
      _ -> :error
    end
  rescue
    _ -> :error
  end

  @doc "`value` as JSON text, without spaces (as kotlinx writes it)."
  @spec encode(value()) :: String.t()
  def encode(value), do: value |> iodata() |> IO.iodata_to_binary()

  @doc "The field `key` of an object; `:missing` where there is none (or `value` is no object)."
  @spec get(value(), String.t()) :: value() | :missing
  def get({:object, pairs}, key) do
    case List.keyfind(pairs, key, 0) do
      {^key, value} -> value
      nil -> :missing
    end
  end

  def get(_value, _key), do: :missing

  @doc "The string field `key` of an object; `nil` if it is missing or no string (a number is never one here)."
  @spec string(value(), String.t()) :: String.t() | nil
  def string(value, key) do
    case get(value, key) do
      text when is_binary(text) -> text
      _ -> nil
    end
  end

  @doc "The text of a primitive (a string as it is, a number as it was written, `true`, `false`); `nil` else."
  @spec content(value() | :missing) :: String.t() | nil
  def content(text) when is_binary(text), do: text
  def content({:number, text}), do: text
  def content(value) when is_integer(value), do: Integer.to_string(value)
  def content(value) when is_float(value), do: float_text(value)
  def content(value) when is_boolean(value), do: Atom.to_string(value)
  def content(_value), do: nil

  @doc "Whether `value` is an object."
  @spec object?(value()) :: boolean()
  def object?({:object, _pairs}), do: true
  def object?(_value), do: false

  @doc "The object with `key` set to `value`: in its place where it was there, else at the end (kotlinx's `+`)."
  @spec put(object(), String.t(), value()) :: object()
  def put({:object, pairs}, key, value) do
    if List.keymember?(pairs, key, 0) do
      {:object, List.keyreplace(pairs, key, 0, {key, value})}
    else
      {:object, pairs ++ [{key, value}]}
    end
  end

  @doc "The object without `key` (kotlinx's `-`)."
  @spec delete(object(), String.t()) :: object()
  def delete({:object, pairs}, key), do: {:object, List.keydelete(pairs, key, 0)}

  @doc """
  `value` in a form that compares as kotlinx's `JsonElement`s do: an object's order doesn't count, a number is its
  text, a string differs from a number of the same text.
  """
  @spec normalize(value() | :missing) :: term()
  def normalize({:object, pairs}), do: Map.new(pairs, fn {key, value} -> {key, normalize(value)} end)
  def normalize(list) when is_list(list), do: Enum.map(list, &normalize/1)
  def normalize(value) when is_integer(value) or is_float(value), do: {:number, content(value)}
  def normalize(value), do: value

  # Objects are kept as `{:pairs, pairs}` (every pair, in order) until `spelled/2` has given each number its text
  defp decoders do
    [
      object_push: fn key, value, acc -> [{key, value} | acc] end,
      object_finish: fn acc, old -> {{:pairs, Enum.reverse(acc)}, old} end,
      float: &number/1,
      integer: &number/1
    ]
  end

  defp number(text), do: {:number, text}

  # Each number with its text as it came: Erlang's `json` gives the float decoder its own text (`1e3` as `1.0e3`), so
  # the numbers are taken from `text` itself (`numbers/1`), in the order they came, as the values are walked in it
  defp spelled(value, numbers) do
    {value, _numbers} = spell(value, numbers)
    value
  end

  defp spell({:pairs, pairs}, numbers) do
    {pairs, numbers} =
      Enum.map_reduce(pairs, numbers, fn {key, value}, numbers ->
        {value, numbers} = spell(value, numbers)
        {{key, value}, numbers}
      end)

    {object(pairs), numbers}
  end

  defp spell(list, numbers) when is_list(list), do: Enum.map_reduce(list, numbers, &spell/2)
  defp spell({:number, _parsed}, [text | numbers]), do: {{:number, text}, numbers}
  defp spell(value, numbers), do: {value, numbers}

  # The numbers of a valid JSON `text` as they are written: outside its strings a digit or `-` begins one
  defp numbers(text), do: scan(text, [])

  defp scan(<<>>, found), do: Enum.reverse(found)
  defp scan(<<?", rest::binary>>, found), do: rest |> past_string() |> scan(found)

  defp scan(<<byte, _rest::binary>> = text, found) when byte == ?- or byte in ?0..?9 do
    size = number_length(text, 0)
    scan(binary_part(text, size, byte_size(text) - size), [binary_part(text, 0, size) | found])
  end

  defp scan(<<_byte, rest::binary>>, found), do: scan(rest, found)

  defp past_string(<<?\\, _escaped, rest::binary>>), do: past_string(rest)
  defp past_string(<<?", rest::binary>>), do: rest
  defp past_string(<<_byte, rest::binary>>), do: past_string(rest)
  defp past_string(<<>>), do: <<>>

  defp number_length(<<byte, rest::binary>>, count) when byte in ~c"0123456789+-.eE", do: number_length(rest, count + 1)

  defp number_length(_rest, count), do: count

  # In the order of the first of each key, with its last value
  defp object(pairs) do
    last = Map.new(pairs)
    keys = pairs |> Enum.map(fn {key, _value} -> key end) |> Enum.uniq()
    {:object, Enum.map(keys, &{&1, Map.fetch!(last, &1)})}
  end

  defp blank?(rest), do: rest |> :binary.bin_to_list() |> Enum.all?(&(&1 in [?\s, ?\t, ?\r, ?\n]))

  defp iodata({:object, pairs}) do
    fields = Enum.map(pairs, fn {key, value} -> [JSON.encode_to_iodata!(key), ?:, iodata(value)] end)
    [?{, Enum.intersperse(fields, ?,), ?}]
  end

  defp iodata({:number, text}), do: text
  defp iodata(list) when is_list(list), do: [?[, list |> Enum.map(&iodata/1) |> Enum.intersperse(?,), ?]]
  defp iodata(text) when is_binary(text), do: JSON.encode_to_iodata!(text)
  defp iodata(value) when is_integer(value), do: Integer.to_string(value)
  defp iodata(value) when is_float(value), do: float_text(value)
  defp iodata(true), do: "true"
  defp iodata(false), do: "false"
  defp iodata(nil), do: "null"

  defp float_text(value), do: :erlang.float_to_binary(value, [:short])
end
