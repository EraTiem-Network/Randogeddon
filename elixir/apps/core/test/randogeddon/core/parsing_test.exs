defmodule Randogeddon.Core.ParsingTest do
  # Numbers read strictly, and the string hash (Java's String.hashCode)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Parsing

  test "int_or_nil reads a sign and digits within 32 bits, nothing else" do
    for {text, value} <- [
          {"0", 0},
          {"42", 42},
          {"+7", 7},
          {"-7", -7},
          {"007", 7},
          {"2147483647", 2_147_483_647},
          {"-2147483648", -2_147_483_648},
          {"2147483648", nil},
          {"", nil},
          {" 1", nil},
          {"1 ", nil},
          {"1_000", nil},
          {"4.5", nil},
          {"+", nil},
          {"-", nil},
          {"x", nil},
          {nil, nil}
        ] do
      assert Parsing.int_or_nil(text) == value, inspect(text)
    end
  end

  test "long_or_nil takes 64 bits" do
    assert Parsing.long_or_nil("2147483648") == 2_147_483_648
    assert Parsing.long_or_nil("9223372036854775807") == 9_223_372_036_854_775_807
    assert Parsing.long_or_nil("9223372036854775808") == nil
  end

  test "strict_int names the setting that isn't a number" do
    assert Parsing.strict_int("8001", "INTERNAL_PORT") == {:ok, 8001}
    assert Parsing.strict_int("eighty", "PORT") == {:error, ~s(PORT: "eighty" is not a number)}
  end

  test "Java's String.hashCode" do
    for {text, value} <- [
          {"", 0},
          {"a", 97},
          {"hello", 99_162_322},
          # The well-known one that wraps to the lowest number
          {"polygenelubricants", -2_147_483_648},
          {"brave-otter", 166_440_079},
          # A character outside the BMP counts as its two UTF-16 halves (0xD83D * 31 + 0xDE00)
          {"\u{1F600}", 1_772_899}
        ] do
      assert Parsing.java_string_hash(text) == value, text
    end
  end
end
