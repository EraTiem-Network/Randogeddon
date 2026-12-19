defmodule Randogeddon.Gateway.LineReader do
  @moduledoc """
  A process's output cut into lines as it is read (Archipelago.kt's `cutLines`): lines end as Java's `readLine` ends
  them (`\\n`, `\\r` or both), each is cut to `max` characters while it is read (a longer one is never held whole: at
  most 4 bytes a character are kept), and an empty last line without its end is none. What isn't UTF-8 becomes U+FFFD,
  as Kotlin's reader decodes it. Characters are Unicode code points (Kotlin counts UTF-16 units: a character beyond
  the BMP is one here, two there).
  """

  @enforce_keys [:max]
  defstruct [:max, line: [], kept: 0, open: false, after_cr: false]

  @opaque t :: %__MODULE__{
            max: non_neg_integer(),
            line: iodata(),
            kept: non_neg_integer(),
            open: boolean(),
            after_cr: boolean()
          }

  @doc "A reader cutting lines to `max` characters."
  @spec new(non_neg_integer()) :: t()
  def new(max) when is_integer(max) and max >= 0, do: %__MODULE__{max: max}

  @doc "The lines `data` ends, in order, and the reader with what is left of the last one."
  @spec feed(t(), binary()) :: {[String.t()], t()}
  def feed(%__MODULE__{} = reader, data) when is_binary(data), do: scan(data, reader, [])

  @doc "The last line, if one has begun (the output's end)."
  @spec finish(t()) :: [String.t()]
  def finish(%__MODULE__{open: true} = reader), do: [line(reader)]
  def finish(%__MODULE__{}), do: []

  defp scan(<<"\n", rest::binary>>, %__MODULE__{after_cr: true} = reader, lines) do
    scan(rest, %{reader | after_cr: false}, lines)
  end

  defp scan("", reader, lines), do: {Enum.reverse(lines), reader}

  defp scan(data, reader, lines) do
    case :binary.match(data, ["\n", "\r"]) do
      :nomatch ->
        {Enum.reverse(lines), %{append(reader, data) | after_cr: false}}

      {at, 1} ->
        <<piece::binary-size(^at), separator, rest::binary>> = data
        reader = append(reader, piece)
        next = %__MODULE__{max: reader.max, after_cr: separator == ?\r}
        scan(rest, next, [line(reader) | lines])
    end
  end

  defp append(reader, ""), do: reader
  defp append(%__MODULE__{max: max, kept: kept} = reader, _piece) when kept >= max * 4, do: %{reader | open: true}

  defp append(%__MODULE__{max: max, kept: kept} = reader, piece) do
    room = max * 4 - kept
    taken = if byte_size(piece) <= room, do: piece, else: binary_part(piece, 0, room)
    %{reader | line: [reader.line, taken], kept: kept + byte_size(taken), open: true}
  end

  defp line(reader) do
    text = reader.line |> IO.iodata_to_binary() |> String.replace_invalid()
    binary_part(text, 0, prefix_size(text, reader.max, 0))
  end

  # The bytes of text's first n code points
  defp prefix_size(_text, 0, size), do: size

  defp prefix_size(text, n, size) do
    case text do
      <<_::utf8, rest::binary>> -> prefix_size(rest, n - 1, size + byte_size(text) - byte_size(rest))
      _ -> size
    end
  end
end
