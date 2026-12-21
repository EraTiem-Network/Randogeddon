defmodule Randogeddon.Core.Parsing do
  @moduledoc """
  Numbers read from text as Kotlin's `toIntOrNull` and `toLongOrNull` read them, which the Kotlin gateway uses for its
  settings and the releases' names: an optional sign and digits, nothing else (no spaces, no `_`), and nothing that
  doesn't fit into 32 (or 64) bits. `Integer.parse/1` takes more than that. And Java's `String.hashCode()`, which the
  Kotlin stores lock by (SessionStores.kt).
  """

  import Bitwise

  @doc "`text` as a number that fits into `bits` signed bits; `nil` for anything else (Kotlin's `toIntOrNull`)."
  @spec int_or_nil(String.t() | nil, pos_integer()) :: integer() | nil
  def int_or_nil(text, bits \\ 32)

  def int_or_nil(text, bits) when is_binary(text) do
    if integer_text?(text) do
      value = String.to_integer(text)
      limit = 1 <<< (bits - 1)
      if value >= -limit and value < limit, do: value
    end
  end

  def int_or_nil(_text, _bits), do: nil

  @doc "As `int_or_nil/2` for 64 bits (Kotlin's `toLongOrNull`)."
  @spec long_or_nil(String.t() | nil) :: integer() | nil
  def long_or_nil(text), do: int_or_nil(text, 64)

  @doc "`text` as Kotlin's `toInt()` reads it, else why the start stops, with the setting's `name`."
  @spec strict_int(String.t(), String.t()) :: {:ok, integer()} | {:error, String.t()}
  def strict_int(text, name) do
    case int_or_nil(text) do
      nil -> {:error, "#{name}: #{inspect(text)} is not a number"}
      value -> {:ok, value}
    end
  end

  @doc "Java's `String.hashCode()`: over the UTF-16 code units, 32 bits with a sign."
  @spec java_string_hash(String.t()) :: integer()
  def java_string_hash(text) do
    units = :unicode.characters_to_binary(text, :utf8, {:utf16, :big})

    hash =
      for <<unit::16 <- units>>, reduce: 0 do
        acc -> band(31 * acc + unit, 0xFFFF_FFFF)
      end

    if hash >= 0x8000_0000, do: hash - 0x1_0000_0000, else: hash
  end

  defp integer_text?(<<sign, digits::binary>>) when sign in [?+, ?-], do: digits?(digits)
  defp integer_text?(text), do: digits?(text)

  defp digits?(""), do: false
  defp digits?(text), do: text |> :binary.bin_to_list() |> Enum.all?(&(&1 in ?0..?9))
end
