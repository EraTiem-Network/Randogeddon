defmodule Randogeddon.Gateway.LineReaderTest do
  # A process's lines cut as they are read, ended as Java's readLine ends them (LogBufferTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.LineReader
  alias Randogeddon.Gateway.Processes

  # All of text's lines, fed in pieces of `size` bytes
  defp lines(text, max, size) do
    {lines, reader} =
      text
      |> pieces(size, [])
      |> Enum.reduce({[], LineReader.new(max)}, fn piece, {lines, reader} ->
        {more, reader} = LineReader.feed(reader, piece)
        {lines ++ more, reader}
      end)

    lines ++ LineReader.finish(reader)
  end

  defp pieces(text, size, acc) when byte_size(text) <= size, do: Enum.reverse([text | acc])

  defp pieces(text, size, acc) do
    <<piece::binary-size(^size), rest::binary>> = text
    pieces(rest, size, [piece | acc])
  end

  test "a process's lines are cut as they are read, and end as readLine ends them" do
    max = Processes.max_log_line()
    text = String.duplicate("a", 1_048_576) <> "\nshort\r\nmac\rlast"

    for size <- [7, 8192, byte_size(text)] do
      assert lines(text, max, size) == [String.duplicate("a", max), "short", "mac", "last"], "pieces of #{size}"
    end

    # Empty lines stay; a last line break makes no line of its own
    assert lines("\nx\n", 10, 1) == ["", "x"]
    assert lines("", 10, 1) == []
    assert lines("\r\r\n\n", 10, 1) == ["", "", ""]
  end

  test "a line is cut by characters, what isn't UTF-8 becomes U+FFFD" do
    assert lines(String.duplicate("ä", 30) <> "\n", 20, 3) == [String.duplicate("ä", 20)]
    assert lines(<<"ok", 0xFF, "\n">>, 20, 1) == ["ok\uFFFD"]
    # A character cut by a piece's end is whole in the line
    assert lines("€uro\n", 20, 1) == ["€uro"]
  end
end
