defmodule Randogeddon.Tracker.Sessions.Replay do
  @moduledoc """
  A finished session from its first event to its last, for the web app to play again: every item sent, the slots'
  goals and releases, and when each locked slot opened, in columns of the same length (tens of thousands of rows).

    * `from`, `to`: its first event and its finish (epoch ms); `at`: each row's time, in seconds after the row before
    * `kind`: 0 any item, 1 a progression item, 2 a useful one, 3 a trap, 4 a goal, 5 a release, 6 a slot opens
    * `by`: whose check it was, or the slot the row is about; 0: nobody's check (a cheat, the lock slot, the server)
    * `for`: who got the item; 0: nobody on the dashboard (a key, which goes to the lock slot)
    * `item`: a progression item's name in `items`, counted from 1; 0: none

  From the feed's lines in the database, else (a session from before they were kept) from its events, which have no
  names. Made once per finish and kept (`Dashboards`).
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Core.Stores.FeedLines
  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.Dashboards
  alias Randogeddon.Tracker.State.Model

  @types ~w(item handout unlock goal release cheat)
  @items ~w(item handout unlock)
  @goal 4
  @release 5
  @open 6

  # How many of the database's rows are read at once
  @batch 2000

  @typedoc "One row: its time (epoch ms), its kind, whose, for whom, the item's name."
  @type row :: {integer(), 0..6, integer(), integer(), String.t() | nil}

  @doc "The replay of session `id`, finished with `archive`, as JSON."
  @spec json(String.t(), Archives.archive()) :: String.t()
  def json(id, %{"summary" => summary}) do
    finished = summary["finishedAt"]

    case Dashboards.get(__MODULE__, id) do
      {^finished, json} ->
        json

      _none_or_of_an_earlier_finish ->
        json = id |> heard() |> of(summary) |> ApiJson.encode()
        :ok = Dashboards.put(__MODULE__, id, {finished, json})
        json
    end
  end

  @doc "Session `id`'s replay is made anew when it is asked for again."
  @spec forget(String.t()) :: :ok
  def forget(id), do: Dashboards.forget(__MODULE__, id)

  @doc "The replay of the feed's `events` (`ViewJson.feed_event/1`'s, oldest first) for the `summary`'s slots."
  @spec of(Enumerable.t(ApiJson.object()), ApiJson.object()) :: ApiJson.object()
  def of(events, summary) do
    players = summary["players"] || []
    known = MapSet.new(players, & &1["slot"])
    locks = for %{"slot" => slot, "lock" => %{"unlocked" => true} = lock} = p <- players, do: {slot, p["name"], lock}

    rows = Enum.flat_map(events, &rows(&1, known, locks))
    rows = Enum.sort_by(opened_once(rows) ++ opened_unheard(rows, locks, players, summary), &elem(&1, 0))
    columns(rows, summary["finishedAt"])
  end

  # ------------------------------------------------------------------------------------------------------- the rows

  defp rows(%{"type" => type, "ts" => ts} = e, known, locks) when type in @items do
    by = if e["cheat"], do: 0, else: shown(e["sender"], known)
    kind = kind(e["flags"] || 0)
    item = {ts, kind, by, shown(e["receiver"], known), if(kind == 1, do: e["itemName"])}

    opens =
      if type == "unlock", do: for({slot, _name, %{"key" => key}} <- locks, key == e["itemName"], do: slot), else: []

    [item | Enum.map(opens, &opens(ts, &1))]
  end

  defp rows(%{"type" => type, "ts" => ts, "slot" => slot}, known, _locks) when type in ["goal", "release"] do
    kind = if type == "goal", do: @goal, else: @release
    if slot in known, do: [{ts, kind, slot, slot, nil}], else: []
  end

  defp rows(%{"type" => "cheat", "cheatAction" => "unlock", "ts" => ts, "cheatSlot" => name}, _known, locks),
    do: for({slot, ^name, _lock} <- locks, do: opens(ts, slot))

  defp rows(_other, _known, _locks), do: []

  defp opens(ts, slot), do: {ts, @open, slot, slot, nil}

  defp shown(slot, known), do: if(slot in known, do: slot, else: 0)

  defp kind(flags) do
    cond do
      Bitwise.band(flags, 1) != 0 -> 1
      Bitwise.band(flags, 4) != 0 -> 3
      Bitwise.band(flags, 2) != 0 -> 2
      true -> 0
    end
  end

  # A second copy of a key opens nothing
  defp opened_once(rows) do
    Enum.uniq_by(rows, fn
      {_ts, @open, slot, _for, _name} -> {:open, slot}
      row -> {row, make_ref()}
    end)
  end

  # An open slot whose key wasn't heard (its events have no names): when its key was found, else its first check
  defp opened_unheard(rows, locks, players, summary) do
    heard = for {_ts, @open, slot, _for, _name} <- rows, into: MapSet.new(), do: slot
    first = for {ts, kind, by, _for, _name} <- Enum.reverse(rows), kind < @goal, into: %{}, do: {by, ts}
    checked = Map.new(players, &{&1["slot"], &1["firstCheckAt"]})

    for {slot, _name, lock} <- locks, slot not in heard do
      opens(lock["foundAt"] || first[slot] || checked[slot] || summary["finishedAt"], slot)
    end
  end

  # ---------------------------------------------------------------------------------------------------- the columns

  defp columns(rows, finished) do
    from = if rows == [], do: finished, else: rows |> hd() |> elem(0)
    names = rows |> Enum.map(&elem(&1, 4)) |> Enum.reject(&is_nil/1) |> Enum.uniq()
    index = names |> Enum.with_index(1) |> Map.new()

    # Seconds from the start, so that what is cut off doesn't add up over the rows
    seconds = Enum.map(rows, &div(elem(&1, 0) - from, 1000))

    %{
      "from" => from,
      "to" => max(finished, from),
      "at" => Enum.zip_with(seconds, [0 | seconds], &-/2),
      "kind" => Enum.map(rows, &elem(&1, 1)),
      "by" => Enum.map(rows, &elem(&1, 2)),
      "for" => Enum.map(rows, &elem(&1, 3)),
      "item" => Enum.map(rows, &Map.get(index, elem(&1, 4), 0)),
      "items" => names
    }
  end

  # --------------------------------------------------------------------------------------------------- the database

  defp heard(id) do
    if FeedLines.last(id),
      do: batches(nil, &FeedLines.after_line(id, &1, @types, @batch), fn {_id, json} -> JSON.decode!(json) end),
      else: batches(0, &events(id, &1), fn {_id, event} -> event end)
  end

  # Batch after batch, each after the last one's number; one at a time in memory
  defp batches(first, read, event) do
    first
    |> Stream.unfold(fn last ->
      case read.(last) do
        [] -> nil
        rows -> {rows, rows |> List.last() |> elem(0)}
      end
    end)
    |> Stream.flat_map(fn rows -> rows |> Enum.map(event) |> Enum.reject(&is_nil/1) end)
  end

  defp events(id, last), do: id |> SessionEvents.read_after(last, @batch) |> Enum.map(&{&1.id, event(&1)})

  # A game server's packet as its line would be, without names; `nil`: nothing for the replay
  defp event(%{kind: "packet", at_ms: ts, packet: json}) do
    case Model.decode(json) do
      {:ok, %{"cmd" => "PrintJSON", "type" => type, "item" => item, "receiving" => to}}
      when type in ["ItemSend", "ItemCheat"] ->
        item = Model.network_item!(item)
        base = %{"type" => "item", "ts" => ts, "sender" => item.player, "receiver" => to, "flags" => item.flags}
        Map.put(base, "cheat", type == "ItemCheat")

      {:ok, %{"cmd" => "PrintJSON", "type" => type, "slot" => slot}} when type in ["Goal", "Release"] ->
        %{"type" => String.downcase(type), "ts" => ts, "slot" => slot}

      _other ->
        nil
    end
  end

  defp event(_other), do: nil
end
