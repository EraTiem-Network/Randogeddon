defmodule Randogeddon.Tracker.Spoiler.Paths do
  @moduledoc """
  The playthrough's paths, from the spoiler log's `Paths:` line on (Spoilers.kt's `paths`): `Location (Slot)`, then a
  line a step, indented, `Region -> Entrance` (`=>` before all but the first), and at last the region it lies in. Each
  step's region, in order. The slot is one of the seed's (a name may have brackets of its own), else what the last
  bracket holds. The paths end with the log, or at a line that isn't one of theirs.

  Kept as one binary (`rows`: each path's location, slot and regions with their sizes before them), which goes from
  process to process by reference, and made into `PathEntry`s where they are asked for (`page/5`). Pure functions.
  """

  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.Spoiler.SlotNames

  defmodule PathEntry do
    @moduledoc "The way to an item of the playthrough: `location` of `slot`'s world, the `regions` passed to it."

    @enforce_keys [:location, :slot, :regions]
    defstruct [:location, :slot, :regions]

    @type t :: %__MODULE__{location: String.t(), slot: String.t(), regions: [String.t()]}
  end

  defstruct rows: ""

  @type t :: %__MODULE__{rows: binary()}

  @doc "The paths of the log from line `from` (`Paths:`) on, told apart by the seed's slots `names`."
  @spec read(Lines.t(), non_neg_integer(), [String.t()]) :: t()
  def read(%Lines{} = lines, from, names) do
    slots = SlotNames.new(names)

    rows =
      lines
      |> Lines.reduce_while(from + 1, {[], nil}, fn line, _n, acc -> take(String.trim_trailing(line), acc, slots) end)
      |> ended()

    %__MODULE__{rows: rows |> Enum.reverse() |> IO.iodata_to_binary()}
  end

  # The paths read, the newest first, and the open one: its location and slot, its regions (the newest first)
  defp take("", acc, _slots), do: {:cont, acc}

  defp take(line, {rows, open} = acc, slots) do
    if String.trim_leading(line) != line,
      do: {:cont, {rows, with_region(open, line)}},
      else: next(line, ended(acc), slots)
  end

  defp next(line, rows, slots) do
    case head(line, slots) do
      nil -> {:halt, {rows, nil}}
      head -> {:cont, {rows, {head, []}}}
    end
  end

  # `Location (Slot)`
  defp head(line, slots) do
    if String.ends_with?(line, ")") do
      case opens_at(line, slots) do
        open when is_integer(open) and open > 0 ->
          {binary_part(line, 0, open), binary_part(line, open + 2, byte_size(line) - open - 3)}

        _none ->
          nil
      end
    end
  end

  defp opens_at(line, slots) do
    case {SlotNames.at_end(slots, line), line |> :binary.matches(" (") |> List.last()} do
      {{_rank, open}, _last} -> open
      {nil, {open, _size}} -> open
      {nil, nil} -> nil
    end
  end

  defp with_region(nil, _line), do: nil
  defp with_region({head, regions}, line), do: {head, [region(String.trim(line)) | regions]}

  defp region(step) do
    [region | _entrance] = step |> String.replace_prefix("=>", "") |> String.trim() |> :binary.split(" -> ")
    region
  end

  defp ended({rows, nil}), do: rows

  defp ended({rows, {{location, slot}, regions}}) do
    row = [sized(location), sized(slot), <<length(regions)::32>> | regions |> Enum.reverse() |> Enum.map(&sized/1)]
    [row | rows]
  end

  defp sized(text), do: [<<byte_size(text)::32>>, text]

  @doc "All of them, in the log's order."
  @spec to_list(t()) :: [PathEntry.t()]
  def to_list(%__MODULE__{rows: rows}), do: paths(rows, [])

  defp paths("", acc), do: Enum.reverse(acc)

  defp paths(rows, acc) do
    {location, rows} = text(rows)
    {slot, <<count::32, rows::binary>>} = text(rows)
    {regions, rows} = Enum.map_reduce(1..count//1, rows, fn _n, rows -> text(rows) end)
    paths(rows, [%PathEntry{location: location, slot: slot, regions: regions} | acc])
  end

  defp text(<<size::32, text::binary-size(size), rest::binary>>), do: {text, rest}

  @doc """
  A page of the ones in `slot`'s world (`nil`: any) whose location or one of whose regions contains `query` (any case;
  empty: all): how many there are in all, the place the page starts at, and its paths.
  """
  @spec page(t(), String.t() | nil, String.t(), integer(), pos_integer()) ::
          {non_neg_integer(), non_neg_integer(), [PathEntry.t()]}
  def page(%__MODULE__{} = paths, slot, query, from, count) do
    found = paths |> to_list() |> Enum.filter(&(slot == nil or &1.slot == slot)) |> containing(query)
    total = length(found)
    from = from |> max(0) |> min(total)
    {total, from, Enum.slice(found, from, count)}
  end

  defp containing(paths, ""), do: paths

  defp containing(paths, query) do
    matcher = Lines.matcher(query)
    Enum.filter(paths, &Enum.any?([&1.location | &1.regions], fn text -> Lines.matches?(matcher, text) end))
  end
end
