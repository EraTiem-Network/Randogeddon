defmodule Randogeddon.Tracker.Sessions.FinalArchive do
  @moduledoc """
  What a session's dashboard shows for good once it is finished (SessionLifecycle.kt's `finish`, the archive): its live
  summary and its slots' details with nobody playing on. The session time and the connections still open end at the
  finish, nobody is online, the pack counts are the last known; each slot's last pack items are its final inventory.
  """

  alias Randogeddon.Core.Models.PopTrackerReport
  alias Randogeddon.Tracker.Sessions.SummaryJson

  @doc """
  The archive of `summary` (as `LiveViews.build/2` gives it) and `details` (`LiveRounds.details/1`), finished at `ms`
  (epoch) by `by` (`nil`: by itself), with the slots' last pack `items`.
  """
  @spec of(SummaryJson.object(), [SummaryJson.object()], String.t() | nil, integer(), %{
          optional(integer()) => PopTrackerReport.t()
        }) :: SummaryJson.object()
  def of(summary, details, by, ms, items) do
    items = Map.new(items, fn {slot, report} -> {Integer.to_string(slot), PopTrackerReport.fields(report)} end)
    SummaryJson.archived(summary(summary, ms), Enum.map(details, &detail(&1, ms)), by, items)
  end

  defp summary(live, ms) do
    worlds = Enum.map(live["players"] || [], &world(&1, ms))
    people = Enum.map(live["people"] || [], &person(&1, worlds))
    totals = Map.put(live["totals"] || %{}, "online", 0)

    live
    |> Map.merge(%{"players" => worlds, "people" => people, "totals" => totals, "finishedAt" => ms})
    # The session time ends here
    |> Map.put("sessionTimeMs", ended(live["sessionTimeMs"], live["sessionRunningSince"], ms))
    |> Map.drop(["finishesAt", "sessionRunningSince"])
    |> SummaryJson.with_pack_not_live()
  end

  # Nobody plays on in the archive: connections still open end here
  defp world(world, ms) do
    world
    |> Map.merge(%{"playTimeMs" => ended(world["playTimeMs"], world["onlineSince"], ms), "online" => false})
    |> Map.delete("onlineSince")
  end

  defp person(person, worlds) do
    slots = person["slots"] || []
    played = for %{"slot" => slot} = world <- worlds, slot in slots, do: world["playTimeMs"]
    Map.merge(person, %{"online" => false, "playTimeMs" => Enum.sum(played)})
  end

  # A time counted so far, with what ran since then up to `ms`
  defp ended(so_far, nil, _ms), do: so_far || 0
  defp ended(so_far, since, ms), do: (so_far || 0) + max(ms - since, 0)

  defp detail(detail, ms) do
    detail
    |> Map.put("sessions", Enum.map(detail["sessions"] || [], &Map.put_new(&1, "end", ms)))
    |> SummaryJson.with_pack_not_live()
  end
end
