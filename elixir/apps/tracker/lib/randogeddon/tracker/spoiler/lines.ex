defmodule Randogeddon.Tracker.Spoiler.Lines do
  @moduledoc """
  A spoiler log's text by its lines, without a list of them: the text itself, one binary, and where each line starts
  and how long it is (`rows`, 8 bytes a line). Both are binaries the runtime shares between processes by reference, so
  a log of hundreds of thousands of lines is handed from one process to another, or read from a table, for the price of
  a few words; a line is a part of the text, never a copy (`line/2`).

  The lines are Kotlin's `lines()`: they end at `\\r\\n`, `\\n` or `\\r`, and after the last one comes another (an empty
  one, where the text ends with a line break).
  """

  @row 8

  @enforce_keys [:text, :rows, :count]
  defstruct [:text, :rows, :count]

  @type t :: %__MODULE__{text: binary(), rows: binary(), count: pos_integer()}

  @typedoc "What `reduce_while/4` does with a line: the line, its number, what was made so far."
  @type step(acc) :: (String.t(), non_neg_integer(), acc -> {:cont, acc} | {:halt, acc})

  @doc "`text` by its lines; bytes that are no UTF-8 as the replacement character, as Kotlin reads them."
  @spec new(binary()) :: t()
  def new(text) do
    text = String.replace_invalid(text)

    {rows, last} =
      text
      |> :binary.matches(["\r\n", "\n", "\r"])
      |> Enum.map_reduce(0, fn {at, size}, start -> {<<start::32, at - start::32>>, at + size} end)

    rows = IO.iodata_to_binary([rows, <<last::32, byte_size(text) - last::32>>])
    %__MODULE__{text: text, rows: rows, count: div(byte_size(rows), @row)}
  end

  @doc "Where line `n` (from 0) starts in the text, and its size, in bytes."
  @spec at(t(), non_neg_integer()) :: {non_neg_integer(), non_neg_integer()}
  def at(%__MODULE__{rows: rows}, n) do
    <<start::32, size::32>> = binary_part(rows, n * @row, @row)
    {start, size}
  end

  @doc "Line `n` (from 0), without its line break."
  @spec line(t(), non_neg_integer()) :: String.t()
  def line(%__MODULE__{text: text} = lines, n) do
    {start, size} = at(lines, n)
    binary_part(text, start, size)
  end

  @doc "The lines from line `from` on, `count` at most."
  @spec slice(t(), non_neg_integer(), non_neg_integer()) :: [String.t()]
  def slice(%__MODULE__{} = lines, from, count),
    do: for(n <- from..(min(from + count, lines.count) - 1)//1, do: line(lines, n))

  @doc """
  `fun` for each line from line `from` on, with its number and what the one before made (`{:cont, acc}`), until it
  says `{:halt, acc}` or the lines end.
  """
  @spec reduce_while(t(), non_neg_integer(), acc, step(acc)) :: acc when acc: term()
  def reduce_while(%__MODULE__{count: count}, n, acc, _fun) when n >= count, do: acc

  def reduce_while(%__MODULE__{} = lines, n, acc, fun) do
    case fun.(line(lines, n), n, acc) do
      {:cont, acc} -> reduce_while(lines, n + 1, acc, fun)
      {:halt, acc} -> acc
    end
  end

  @doc "The number of the first line from line `from` on that is `wanted?`; `nil`: none is."
  @spec find(t(), non_neg_integer(), (String.t() -> boolean())) :: non_neg_integer() | nil
  def find(%__MODULE__{} = lines, from, wanted?) do
    reduce_while(lines, from, nil, fn line, n, _none -> if wanted?.(line), do: {:halt, n}, else: {:cont, nil} end)
  end

  @doc "What tells the texts that contain `query`, any case (`matches?/2`): `query` is taken as it is, no pattern."
  @spec matcher(String.t()) :: Regex.t()
  def matcher(query), do: query |> Regex.escape() |> Regex.compile!("iu")

  @doc "Whether `text` contains what `matcher` was made of (`matcher/1`)."
  @spec matches?(Regex.t(), String.t()) :: boolean()
  def matches?(matcher, text), do: Regex.match?(matcher, text)
end
