defmodule Randogeddon.Gateway.LogBuffer do
  @moduledoc """
  The last `capacity` lines of a log, numbered from 1 for as long as the gateway runs (GameServer.kt's `LogBuffer`):
  a game server's output for the panel, which pages through it by number. A value: its owner (the game server's
  process) keeps it.
  """

  @enforce_keys [:capacity]
  defstruct [:capacity, :lines, size: 0, last: 0]

  @typedoc "One line: its number `n`, when it was added (`ts`, epoch milliseconds) and its `text` (shared's `LogLine`)."
  @type line :: %{n: pos_integer(), ts: integer(), text: String.t()}

  @typedoc "Lines after an asked-for number; `last` is the number to ask with next time (shared's `LogLines`)."
  @type lines :: %{lines: [line()], last: non_neg_integer()}

  @type t :: %__MODULE__{
          capacity: pos_integer(),
          lines: :queue.queue(line()),
          size: non_neg_integer(),
          last: non_neg_integer()
        }

  @doc "An empty buffer of `capacity` lines."
  @spec new(pos_integer()) :: t()
  def new(capacity) when is_integer(capacity) and capacity > 0, do: %__MODULE__{capacity: capacity, lines: :queue.new()}

  @doc "`text` added as the next line; the oldest goes when there are more than `capacity`."
  @spec add(t(), String.t()) :: t()
  def add(%__MODULE__{} = buffer, text) do
    n = buffer.last + 1
    lines = :queue.in(%{n: n, ts: System.system_time(:millisecond), text: text}, buffer.lines)

    if buffer.size + 1 > buffer.capacity do
      %{buffer | lines: :queue.drop(lines), last: n}
    else
      %{buffer | lines: lines, size: buffer.size + 1, last: n}
    end
  end

  @doc """
  The lines numbered above `since`; with 0, all that are kept. At most `limit` at once: then `last` is the last one's
  number, to ask on from.
  """
  @spec since(t(), non_neg_integer(), non_neg_integer() | :infinity) :: lines()
  def since(%__MODULE__{} = buffer, since, limit \\ :infinity) do
    kept = :queue.to_list(buffer.lines)
    # Numbered without gaps: the first one wanted is found by its number
    from =
      case kept do
        [%{n: first} | _] -> (since - first + 1) |> max(0) |> min(buffer.size)
        [] -> 0
      end

    wanted = Enum.drop(kept, from)

    if limit == :infinity or buffer.size - from <= limit do
      %{lines: wanted, last: buffer.last}
    else
      part = Enum.take(wanted, limit)
      %{lines: part, last: last_number(part, since)}
    end
  end

  defp last_number([], since), do: since
  defp last_number(part, _since), do: List.last(part).n

  @doc "Every line kept, oldest first."
  @spec all(t()) :: [line()]
  def all(%__MODULE__{lines: lines}), do: :queue.to_list(lines)
end
