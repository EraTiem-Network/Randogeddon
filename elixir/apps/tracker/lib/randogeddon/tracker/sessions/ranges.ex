defmodule Randogeddon.Tracker.Sessions.Ranges do
  @moduledoc """
  The long lists by ranges: a list is filtered as a whole and answered from a place on, so many rows at most, with how
  many there are in all, so that the web app's scroll bar knows its length. The feed's events (`feed/4`), a slot's
  checks (`checks/3`) and items (`sent_items/2`, `received_items/2`), from their JSON objects (a live state's, a kept
  dashboard's and an archive's are the same here); `range/4` a page of any of them.

  A search is any case, in one of the row's names or texts; an empty one takes every row. Pure functions.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.FeedLines
  alias Randogeddon.Tracker.Spoiler.Lines
  alias Randogeddon.Tracker.State.IdSet

  # The most rows answered at once (`RANGE_MAX`, `EventRange.MAX`)
  @most 200

  @progression 1

  @items ~w(item handout)
  @keys ~w(unlock goal release collect)
  @others ~w(chat join part countdown cheat)

  # Who takes part in an event, and what a search looks at
  @slots ~w(slot sender receiver finder)
  @texts ~w(playerName senderName receiverName finderName itemName locationName message cheatBy cheatSlot cheatValue
            link linkSource)

  @doc "The most rows answered at once."
  @spec most() :: pos_integer()
  def most, do: @most

  @doc "The rows of `all` from `from` on (kept within it), at most `count` (1 to `most`): where they start, the rows."
  @spec range([row], integer() | nil, integer() | nil, pos_integer()) :: {non_neg_integer(), [row]} when row: term()
  def range(all, from, count, most \\ @most) do
    {start, count} = window(length(all), from, count, most)
    {start, Enum.slice(all, start, count)}
  end

  @doc "Where a range of `total` rows starts, kept within them, and how many are asked for (1 to `most`)."
  @spec window(non_neg_integer(), integer() | nil, integer() | nil, pos_integer()) :: {non_neg_integer(), pos_integer()}
  def window(total, from, count, most \\ @most) do
    {from |> given(0) |> max(0) |> min(total), count |> given(most) |> max(1) |> min(most)}
  end

  defp given(nil, default), do: default
  defp given(value, _default), do: value

  @doc "What `kind` stands for: its event types (`nil`: all), and whether only what brings progression."
  @spec kind(String.t()) :: {[String.t()] | nil, boolean()}
  def kind("progression"), do: {@items, true}
  def kind("items"), do: {@items, false}
  def kind("keys"), do: {@keys, false}
  def kind("hints"), do: {["hint"], false}
  def kind("links"), do: {["link"], false}
  def kind("other"), do: {@others, false}
  def kind(_all), do: {nil, false}

  @doc "The feed's `event` as `Randogeddon.Core.Stores.FeedLines` keeps it."
  @spec line(ApiJson.object()) :: FeedLines.line()
  def line(event) do
    %{
      id: event["id"],
      type: event["type"],
      progression: progression?(event),
      slots: for(key <- @slots, slot = event[key], uniq: true, do: slot),
      texts: texts(event),
      json: ApiJson.encode(event)
    }
  end

  @doc """
  Of `events` (oldest first, as kept) the ones the feed shows, newest first: those one of `slots` takes part in (`nil`:
  anyone), of the kind `kind` (`progression`, `items`, `keys`, `hints`, `links`, `other`; anything else: all) and with
  `query` in one of their names or texts.
  """
  @spec feed([ApiJson.object()], [integer()] | nil, String.t(), String.t()) :: [ApiJson.object()]
  def feed(events, slots, kind, query) do
    says? = searched(query, &texts/1)
    kind = kind(kind)
    events |> Enum.reverse() |> Enum.filter(&(of_slots?(&1, slots) and of_kind?(&1, kind) and says?.(&1)))
  end

  defp texts(event), do: for(key <- @texts, text = event[key], do: text)

  defp of_slots?(_event, nil), do: true
  defp of_slots?(event, slots), do: Enum.any?(@slots, &(event[&1] != nil and event[&1] in slots))

  defp of_kind?(event, {types, progression}),
    do: (types == nil or event["type"] in types) and (not progression or progression?(event))

  defp progression?(event), do: Bitwise.band(Map.get(event, "flags", 0), @progression) != 0

  @doc "The checks of a slot's `detail` as its panel lists them, available now or the rest of its remaining ones."
  @spec checks(ApiJson.object(), :available | :missing, String.t()) :: [String.t()]
  def checks(detail, list, query), do: detail |> listed(list) |> Enum.filter(searched(query, &[&1]))

  defp listed(detail, :available), do: shown_available(detail)

  defp listed(detail, :missing) do
    shown = detail |> shown_available() |> IdSet.new()
    detail |> Map.get("missing", []) |> Enum.reject(&IdSet.member?(shown, &1))
  end

  @doc """
  The checks a slot's panel lists as available now: the pack's where its count is the pack's (unless the slot's choice
  is the session's logic), else the session's logic's.
  """
  @spec shown_available(ApiJson.object()) :: [String.t()]
  def shown_available(%{"packAvailableLocations" => locations, "availableBy" => by})
      when is_list(locations) and by != "OURS",
      do: locations

  def shown_available(%{"packAvailableLocations" => locations} = detail)
      when is_list(locations) and not is_map_key(detail, "availableBy"),
      do: locations

  def shown_available(detail), do: Map.get(detail, "availableLocations", [])

  @doc "What the locations of a slot's `detail` held, those with `query` in their item, receiver or location."
  @spec sent_items(ApiJson.object(), String.t()) :: [ApiJson.object()]
  def sent_items(detail, query) do
    detail |> Map.get("sentItems", []) |> Enum.filter(searched(query, &row(&1, ["item", "to", "location"])))
  end

  @doc "What the slot of `detail` received, newest first, those with `query` in their item, sender or location."
  @spec received_items(ApiJson.object(), String.t()) :: [ApiJson.object()]
  def received_items(detail, query) do
    detail
    |> Map.get("items", [])
    |> Enum.reverse()
    |> Enum.filter(searched(query, &row(&1, ["item", "from", "location"])))
  end

  # A row as one text: a search may go over its names
  defp row(item, keys), do: [Enum.map_join(keys, " ", &item[&1])]

  # Whether `query` is in one of the texts `texts_of` finds in a row
  defp searched("", _texts_of), do: fn _row -> true end

  defp searched(query, texts_of) do
    matcher = Lines.matcher(query)
    fn row -> row |> texts_of.() |> Enum.any?(&Lines.matches?(matcher, &1)) end
  end
end
