defmodule Randogeddon.Tracker.Spoiler.Placements do
  @moduledoc """
  The seed's placements from the spoiler log's `Locations:` section, one `Location (Finder): Item (Receiver)` a line (a
  multiworld's; the names in brackets are the seed's slots, `Randogeddon.Tracker.Spoiler.SlotNames`, so a bracket in a
  location's name doesn't mislead). Empty without that section (a spoiler level without placements).

  A big seed has hundreds of thousands, so they aren't kept as a list: a row (`rows`, one binary) says where in the
  log's text the location and the item are and which slots they belong to, and only the rows asked for are made into
  `Placement`s, each with parts of the log's text (`page/5`, `received_by/2`). As the log's lines, all of it goes
  from process to process by reference. Pure functions.
  """

  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.Spoiler.SlotNames
  alias Randogeddon.Tracker.State.IdSet

  defmodule Placement do
    @moduledoc "Where an item is: `location` of the world `finder` holds `item` for the world `receiver`."

    @enforce_keys [:location, :finder, :item, :receiver]
    defstruct [:location, :finder, :item, :receiver]

    @type t :: %__MODULE__{location: String.t(), finder: String.t(), item: String.t(), receiver: String.t()}
  end

  # The location's place and size, its slot; the item's place and size, its slot
  @row 20

  @enforce_keys [:text, :slots, :rows]
  defstruct [:text, :slots, :rows]

  @type t :: %__MODULE__{text: binary(), slots: SlotNames.t(), rows: binary()}

  @doc "The placements of the log, told apart by the seed's slots `names`."
  @spec read(Lines.t(), [String.t()]) :: t()
  def read(%Lines{} = lines, names) do
    slots = SlotNames.new(names)

    rows =
      case Lines.find(lines, 0, &(String.trim(&1) == "Locations:")) do
        nil -> []
        start -> rows(lines, start + 1, slots)
      end

    %__MODULE__{text: lines.text, slots: slots, rows: rows |> Enum.reverse() |> IO.iodata_to_binary()}
  end

  # The rows, the newest first. The section ends with the first empty line after its placements
  defp rows(lines, from, slots) do
    {rows, _seen} =
      Lines.reduce_while(lines, from, {[], false}, fn raw, n, {rows, seen} ->
        case String.trim(raw) do
          "" when seen -> {:halt, {rows, true}}
          "" -> {:cont, {rows, false}}
          line -> {:cont, {add(rows, row(line, start_of(lines, raw, n), slots)), true}}
        end
      end)

    rows
  end

  defp add(rows, nil), do: rows
  defp add(rows, row), do: [row | rows]

  # Where the trimmed line starts in the text
  defp start_of(lines, raw, n) do
    {start, _size} = Lines.at(lines, n)
    start + byte_size(raw) - byte_size(String.trim_leading(raw))
  end

  defp row(line, start, slots) do
    with {finder, cut} <- SlotNames.inside(slots, line),
         at = cut + byte_size(SlotNames.name(slots, finder)) + 5,
         rest = binary_part(line, at, byte_size(line) - at),
         {receiver, size} <- SlotNames.at_end(slots, rest) do
      <<start::32, cut::32, finder::16, start + at::32, size::32, receiver::16>>
    end
  end

  @doc "How many there are."
  @spec count(t()) :: non_neg_integer()
  def count(%__MODULE__{rows: rows}), do: div(byte_size(rows), @row)

  @doc "All of them, in the log's order."
  @spec to_list(t()) :: [Placement.t()]
  def to_list(%__MODULE__{} = placements), do: for(n <- all(placements), do: at(placements, n))

  @doc "The placements of the items for the slot `receiver`, in the log's order."
  @spec received_by(t(), String.t()) :: [Placement.t()]
  def received_by(%__MODULE__{} = placements, receiver) do
    case placements.slots.ranks do
      %{^receiver => rank} ->
        placements |> chosen(fn row -> receiver_of(row) == rank end) |> Enum.map(&at(placements, &1))

      _unknown ->
        []
    end
  end

  @doc """
  A page of the ones that are for or in `slot`'s world (`nil`: any) and contain `query` (any case, in one of their four
  names; empty: all): how many there are in all, the place the page starts at, and its placements.
  """
  @spec page(t(), String.t() | nil, String.t(), integer(), pos_integer()) ::
          {non_neg_integer(), non_neg_integer(), [Placement.t()]}
  def page(%__MODULE__{} = placements, slot, query, from, count) do
    found = found(placements, slot, query)
    total = Enum.count(found)
    from = from |> max(0) |> min(total)
    {total, from, found |> Enum.slice(from, count) |> Enum.map(&at(placements, &1))}
  end

  defp found(placements, nil, ""), do: all(placements)

  defp found(placements, slot, query) do
    of_slot? = of_slot(placements, slot)
    matches? = matching(placements, query)
    chosen(placements, &(of_slot?.(&1) and matches?.(&1)))
  end

  defp of_slot(_placements, nil), do: fn _row -> true end

  defp of_slot(placements, slot) do
    rank = placements.slots.ranks[slot]
    fn row -> rank != nil and (finder_of(row) == rank or receiver_of(row) == rank) end
  end

  defp matching(_placements, ""), do: fn _row -> true end

  # The slots' names are looked at once, not once a placement
  defp matching(%{text: text, slots: slots}, query) do
    matcher = Lines.matcher(query)
    named = IdSet.new(for {name, rank} <- slots.ranks, Lines.matches?(matcher, name), do: rank)

    fn <<start::32, size::32, finder::16, item::32, item_size::32, receiver::16>> ->
      IdSet.member?(named, finder) or IdSet.member?(named, receiver) or
        Lines.matches?(matcher, binary_part(text, start, size)) or
        Lines.matches?(matcher, binary_part(text, item, item_size))
    end
  end

  defp finder_of(<<_location::64, finder::16, _rest::binary>>), do: finder
  defp receiver_of(<<_before::144, receiver::16>>), do: receiver

  defp all(placements), do: 0..(count(placements) - 1)//1

  # The numbers of the rows `choose?` takes
  defp chosen(%{rows: rows}, choose?) do
    {numbers, _count} =
      for <<row::binary-size(@row) <- rows>>, reduce: {[], 0} do
        {numbers, n} -> {if(choose?.(row), do: [n | numbers], else: numbers), n + 1}
      end

    Enum.reverse(numbers)
  end

  defp at(%{text: text, slots: slots, rows: rows}, n) do
    <<start::32, size::32, finder::16, item::32, item_size::32, receiver::16>> = binary_part(rows, n * @row, @row)

    %Placement{
      location: binary_part(text, start, size),
      finder: SlotNames.name(slots, finder),
      item: binary_part(text, item, item_size),
      receiver: SlotNames.name(slots, receiver)
    }
  end
end
