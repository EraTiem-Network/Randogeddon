defmodule Randogeddon.Gateway.PackJson do
  @moduledoc """
  PopTracker's JSON as a pack writes it (PackReader.kt's `PackJson`: kotlinx.serialization with `allowComments`,
  `allowTrailingComma` and `isLenient`): comments (`//` to the line's end, `/* */`) and a trailing comma in a list or an
  object are read, and so is a key or a value written without quotes. Elixir's own `JSON` takes none of these, so the
  pack's files are read by this small parser of its own.

  The values keep what kotlinx.serialization's `JsonElement` tells apart: a string (a binary), a value written without
  quotes (`{:lit, text}`: a number, `true`, `false` or a lenient word, as its text: a number's `content` is what the
  pack wrote), `null` (`nil`), a list, and an object (`{:obj, pairs}`, its keys in the file's order; a key written
  twice has its last value at its first place, as a `LinkedHashMap` keeps it). Nothing of it is ever run.

  A file that doesn't parse is `{:error, why}`, `why` naming the offset as kotlinx.serialization does. Lists and
  objects nest at most 512 deep (a deeper file doesn't parse: no stack to run out of).
  """

  @typedoc "A value of a pack's JSON."
  @type value :: String.t() | {:lit, String.t()} | nil | [value()] | {:obj, [{String.t(), value()}]}

  @max_depth 512
  # What ends a value written without quotes
  @delimiters ~c" \t\n\r,:[]{}\""
  # A number as Kotlin's `toDoubleOrNull` takes one (Java's floating literal: a type suffix is allowed)
  @double ~r/\A([+-]?)(\d+\.?\d*|\.\d+)([eE][+-]?\d+)?[fFdD]?\z/

  @doc "`text` parsed; why not, with its offset, for one that isn't PopTracker's JSON."
  @spec parse(String.t()) :: {:ok, value()} | {:error, String.t()}
  def parse(text) when is_binary(text) do
    size = byte_size(text)
    {value, rest} = value(skip(text, size), size, 0)

    case skip(rest, size) do
      "" -> {:ok, value}
      rest -> fail(rest, size, "Expected the input's end")
    end
  catch
    {__MODULE__, why} -> {:error, why}
  end

  @doc "The value of `key` in an object; `nil` where it has none (or it is no object), as for `null`."
  @spec get(value(), String.t()) :: value()
  def get({:obj, pairs}, key) do
    case List.keyfind(pairs, key, 0) do
      {_key, value} -> value
      nil -> nil
    end
  end

  def get(_value, _key), do: nil

  @doc "Whether an object has `key` (`null` its value or not)."
  @spec has?(value(), String.t()) :: boolean()
  def has?({:obj, pairs}, key), do: List.keymember?(pairs, key, 0)
  def has?(_value, _key), do: false

  @doc "An object's keys and values in order; none for anything else."
  @spec pairs(value()) :: [{String.t(), value()}]
  def pairs({:obj, pairs}), do: pairs
  def pairs(_value), do: []

  @doc "Whether `value` is an object."
  @spec object?(value()) :: boolean()
  def object?({:obj, _pairs}), do: true
  def object?(_value), do: false

  @doc "A list's values; none for anything else."
  @spec list(value()) :: [value()]
  def list(value) when is_list(value), do: value
  def list(_value), do: []

  @doc """
  A short text of an object (PackReader.kt's `text`): a string only, trimmed, at most 200 characters; `nil` for
  anything else or an empty one.
  """
  @spec text(value(), String.t()) :: String.t() | nil
  def text(object, key) do
    case get(object, key) do
      text when is_binary(text) -> text |> String.trim() |> String.slice(0, 200) |> non_empty()
      _other -> nil
    end
  end

  @doc ~s[A number of an object, or a string that is one (`"x": "120"`: packs write either); `nil` for others.]
  @spec number(value(), String.t()) :: float() | nil
  def number(object, key) do
    case get(object, key) do
      text when is_binary(text) -> text |> String.trim() |> to_double()
      {:lit, text} -> to_double(text)
      _other -> nil
    end
  end

  @doc """
  A value's text as kotlinx.serialization's `JsonPrimitive.content` gives it: a string's, a value without quotes as
  written, `null` as `\"null\"`; `nil` for a list or an object.
  """
  @spec content(value()) :: String.t() | nil
  def content(text) when is_binary(text), do: text
  def content({:lit, text}), do: text
  def content(nil), do: "null"
  def content(_value), do: nil

  @doc "Whether `value` is a string (`JsonPrimitive.isString`)."
  @spec string?(value()) :: boolean()
  def string?(value), do: is_binary(value)

  @doc "A text as Kotlin's `toDoubleOrNull` reads it (finite numbers only); `nil` for one that isn't a number."
  @spec to_double(String.t()) :: float() | nil
  def to_double(text) do
    case Regex.run(@double, text, capture: :all_but_first) do
      [sign, digits | exponent] -> float(sign, digits, Enum.join(exponent))
      nil -> nil
    end
  end

  defp float(sign, digits, exponent) do
    digits = if String.starts_with?(digits, "."), do: "0" <> digits, else: digits
    digits = if String.ends_with?(digits, "."), do: digits <> "0", else: digits
    digits = if String.contains?(digits, "."), do: digits, else: digits <> ".0"

    case Float.parse(sign <> digits <> exponent) do
      {number, ""} -> number
      _other -> nil
    end
  rescue
    ArgumentError -> nil
  end

  @doc """
  A whole number as kotlinx.serialization's `intOrNull` reads a value written without quotes: an `Int`'s digits only
  (no `3.0`); `nil` for a string or anything else.
  """
  @spec int(value()) :: integer() | nil
  def int({:lit, text}) do
    case Integer.parse(text) do
      {number, ""} when number >= -2_147_483_648 and number <= 2_147_483_647 -> number
      _other -> nil
    end
  end

  def int(_value), do: nil

  @doc "A number rounded as Kotlin's `roundToInt` rounds it: half up, within an `Int`."
  @spec round_int(float()) :: integer()
  def round_int(number) when is_float(number) do
    rounded = Float.floor(number + 0.5)

    cond do
      rounded > 2_147_483_647.0 -> 2_147_483_647
      rounded < -2_147_483_648.0 -> -2_147_483_648
      true -> trunc(rounded)
    end
  end

  defp non_empty(""), do: nil
  defp non_empty(text), do: text

  # ------------------------------------------------------------------------------------------------------ the parser

  # Whitespace and comments before what comes next
  defp skip(<<c, rest::binary>>, size) when c in ~c" \t\n\r", do: skip(rest, size)

  defp skip(<<"//", rest::binary>>, size) do
    case :binary.match(rest, "\n") do
      {at, 1} -> skip(binary_part(rest, at + 1, byte_size(rest) - at - 1), size)
      :nomatch -> ""
    end
  end

  defp skip(<<"/*", rest::binary>> = text, size) do
    case :binary.match(rest, "*/") do
      {at, 2} -> skip(binary_part(rest, at + 2, byte_size(rest) - at - 2), size)
      :nomatch -> fail(text, size, "Unterminated comment")
    end
  end

  defp skip(text, _size), do: text

  defp value(text, size, depth) when depth > @max_depth, do: fail(text, size, "Nested more than #{@max_depth} deep")
  defp value(<<?{, rest::binary>>, size, depth), do: object(skip(rest, size), size, depth + 1, [])
  defp value(<<?[, rest::binary>>, size, depth), do: array(skip(rest, size), size, depth + 1, [])
  defp value(<<?", rest::binary>>, size, _depth), do: string(rest, size, [])
  defp value(text, size, _depth), do: literal(text, size)

  # A list's values (after `[`, or after a comma): its end may follow a comma
  defp array(<<?], rest::binary>>, _size, _depth, acc), do: {Enum.reverse(acc), rest}

  defp array(text, size, depth, acc) do
    {item, rest} = value(text, size, depth)

    case skip(rest, size) do
      <<?,, rest::binary>> -> array(skip(rest, size), size, depth, [item | acc])
      <<?], rest::binary>> -> {Enum.reverse([item | acc]), rest}
      rest -> fail(rest, size, "Expected ',' or ']'")
    end
  end

  # An object's keys and values (after `{`, or after a comma): its end may follow a comma
  defp object(<<?}, rest::binary>>, _size, _depth, acc), do: {{:obj, ordered_pairs(acc)}, rest}

  defp object(text, size, depth, acc) do
    {key, rest} = key(text, size)

    rest =
      case skip(rest, size) do
        <<?:, rest::binary>> -> skip(rest, size)
        rest -> fail(rest, size, "Expected ':'")
      end

    {value, rest} = value(rest, size, depth)

    case skip(rest, size) do
      <<?,, rest::binary>> -> object(skip(rest, size), size, depth, [{key, value} | acc])
      <<?}, rest::binary>> -> {{:obj, ordered_pairs([{key, value} | acc])}, rest}
      rest -> fail(rest, size, "Expected ',' or '}'")
    end
  end

  defp key(<<?", rest::binary>>, size), do: string(rest, size, [])
  defp key(text, size), do: token(text, size)

  # The pairs in their order; a key written twice: its first place, its last value
  defp ordered_pairs(acc) do
    pairs = Enum.reverse(acc)
    keys = Enum.map(pairs, &elem(&1, 0))
    unique = Enum.uniq(keys)

    if length(unique) == length(keys) do
      pairs
    else
      last = Map.new(pairs)
      Enum.map(unique, &{&1, Map.fetch!(last, &1)})
    end
  end

  # A value without quotes: `null`, or its text
  defp literal(text, size) do
    case token(text, size) do
      {"null", rest} -> {nil, rest}
      {word, rest} -> {{:lit, word}, rest}
    end
  end

  defp token(text, size) do
    case token_length(text, 0) do
      0 ->
        fail(text, size, "Unexpected token")

      count ->
        <<word::binary-size(^count), rest::binary>> = text
        {word, rest}
    end
  end

  defp token_length(<<c, _rest::binary>>, n) when c in @delimiters, do: n
  defp token_length(<<_c, rest::binary>>, n), do: token_length(rest, n + 1)
  defp token_length(<<>>, n), do: n

  # A string's text (after its `"`) to its closing quote, its escapes resolved
  defp string(text, size, acc) do
    case :binary.match(text, ["\"", "\\"]) do
      :nomatch ->
        fail(text, size, "Unterminated string")

      {at, 1} ->
        <<chunk::binary-size(^at), mark, rest::binary>> = text

        if mark == ?" do
          {IO.iodata_to_binary([acc, chunk]), rest}
        else
          escape(rest, size, [acc, chunk])
        end
    end
  end

  defp escape(<<c, rest::binary>>, size, acc) when c in ~c(\"\\/), do: string(rest, size, [acc, c])
  defp escape(<<?b, rest::binary>>, size, acc), do: string(rest, size, [acc, 8])
  defp escape(<<?f, rest::binary>>, size, acc), do: string(rest, size, [acc, 12])
  defp escape(<<?n, rest::binary>>, size, acc), do: string(rest, size, [acc, 10])
  defp escape(<<?r, rest::binary>>, size, acc), do: string(rest, size, [acc, 13])
  defp escape(<<?t, rest::binary>>, size, acc), do: string(rest, size, [acc, 9])

  defp escape(<<?u, hex::binary-size(4), rest::binary>> = text, size, acc) do
    case hex(hex) do
      high when high in 0xD800..0xDBFF -> surrogate(high, rest, size, acc)
      low when low in 0xDC00..0xDFFF -> string(rest, size, [acc, <<0xFFFD::utf8>>])
      nil -> fail(text, size, "Invalid escape")
      code -> string(rest, size, [acc, <<code::utf8>>])
    end
  end

  defp escape(text, size, _acc), do: fail(text, size, "Invalid escape")

  # A high surrogate and its low one make one character; alone it is U+FFFD
  defp surrogate(high, <<"\\u", hex::binary-size(4), rest::binary>> = text, size, acc) do
    case hex(hex) do
      low when low in 0xDC00..0xDFFF ->
        code = 0x10000 + Bitwise.bsl(high - 0xD800, 10) + (low - 0xDC00)
        string(rest, size, [acc, <<code::utf8>>])

      _other ->
        string(text, size, [acc, <<0xFFFD::utf8>>])
    end
  end

  defp surrogate(_high, rest, size, acc), do: string(rest, size, [acc, <<0xFFFD::utf8>>])

  defp hex(digits) do
    case Integer.parse(digits, 16) do
      {code, ""} when code >= 0 -> code
      _other -> nil
    end
  end

  @spec fail(binary(), non_neg_integer(), String.t()) :: no_return()
  defp fail(rest, size, what) do
    shown = rest |> binary_part(0, min(byte_size(rest), 20)) |> String.replace_invalid()
    throw({__MODULE__, "Unexpected JSON token at offset #{size - byte_size(rest)}: #{what} at '#{shown}'"})
  end
end
