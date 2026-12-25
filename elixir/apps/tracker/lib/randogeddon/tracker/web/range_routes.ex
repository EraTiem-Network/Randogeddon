defmodule Randogeddon.Tracker.Web.RangeRoutes do
  @moduledoc """
  The long lists by ranges (RangeRoutes.kt), under a session's routes, its members' (`/api/sessions/{id}`) and its share
  link's (`/api/watch/{token}`, behind the watch rate limit: the same rows, none of which has an account's ID, nor why
  a slot's logic doesn't fit): the feed's events (`…/events`, newest first, filtered by `slots` (their numbers,
  separated by commas), `kind` and `q`), a slot's checks (`…/player/{slot}/checks?list=available|missing&q`) and items
  (`…/player/{slot}/items?list=sent|received&q`). Each filters the whole list and answers `from` on, at most `count`
  rows, with the total (`Randogeddon.Tracker.Sessions.Ranges`).

  As in Kotlin these answer a list they don't have, or a slot that isn't a number, with 400 and no body, and no such
  session, share link or slot with 404 and no body.

  The feed keeps at most 500 events: its tracker only puts the names in and hands them over; they are written as JSON,
  filtered and cut in the request's process, so the tracker isn't held up by a search.
  """

  @behaviour Plug

  import Plug.Conn, only: [fetch_query_params: 1, send_resp: 3]

  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.Ranges
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LiveRoutes
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  # The longest search a range route takes (longer: cut)
  @max_query 100

  @type action :: :events | :checks | :items | :watch_events | :watch_checks | :watch_items

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, fetch_query_params(conn), Site.of(conn).live_sessions) end)
  end

  defp answer(:events, conn, sessions), do: events(conn, sessions, member(conn, sessions))
  defp answer(:checks, conn, sessions), do: checks(conn, sessions, &member/2)
  defp answer(:items, conn, sessions), do: items(conn, sessions, &member/2)
  defp answer(:watch_events, conn, sessions), do: events(conn, sessions, LiveRoutes.shared(conn, sessions))
  defp answer(:watch_checks, conn, sessions), do: checks(conn, sessions, &LiveRoutes.shared/2)
  defp answer(:watch_items, conn, sessions), do: items(conn, sessions, &LiveRoutes.shared/2)

  defp member(conn, sessions), do: LiveSessions.get(sessions, conn.path_params["id"] || "")

  # ------------------------------------------------------------------------------------------------- the lists

  defp events(conn, _sessions, nil), do: none(conn)

  defp events(conn, sessions, live) do
    found = sessions |> LiveViews.events(live) |> Ranges.feed(slots(conn), text(conn, "kind"), filter(conn))
    range(conn, "events", found)
  end

  defp checks(conn, sessions, live_of) do
    case text(conn, "list") do
      "available" -> of_slot(conn, sessions, live_of, "checks", &Ranges.checks(&1, :available, filter(conn)))
      "missing" -> of_slot(conn, sessions, live_of, "checks", &Ranges.checks(&1, :missing, filter(conn)))
      _other -> Answers.bad_request(conn)
    end
  end

  defp items(conn, sessions, live_of) do
    case text(conn, "list") do
      "sent" -> of_slot(conn, sessions, live_of, "items", &Ranges.sent_items(&1, filter(conn)))
      "received" -> of_slot(conn, sessions, live_of, "items", &Ranges.received_items(&1, filter(conn)))
      _other -> Answers.bad_request(conn)
    end
  end

  # What `list` makes of the details of the path's `{slot}`
  defp of_slot(conn, sessions, live_of, key, list) do
    case Parsing.int_or_nil(conn.path_params["slot"]) do
      nil -> Answers.bad_request(conn)
      slot -> listed(conn, key, list, detail(sessions, live_of.(conn, sessions), slot))
    end
  end

  defp detail(_sessions, nil, _slot), do: nil
  defp detail(sessions, live, slot), do: LiveViews.detail(sessions, live, slot)

  defp listed(conn, _key, _list, nil), do: none(conn)
  defp listed(conn, key, list, detail), do: range(conn, key, list.(detail))

  defp none(conn), do: send_resp(conn, 404, "")

  defp range(conn, key, found) do
    {from, rows} = Ranges.range(found, number(conn, "from"), number(conn, "count"))
    Answers.json(conn, page(key, length(found), from, rows))
  end

  @doc "`rows` of a list of `total`, from `from` on, as shared's ranges (`EventRange`, ...); `key`: what they are."
  @spec page(String.t(), non_neg_integer(), non_neg_integer(), [term()]) :: %{optional(String.t()) => term()}
  def page(key, total, from, rows), do: %{"total" => total, "from" => from, key => rows}

  # --------------------------------------------------------------------------------------------- the question

  # The slots' numbers (what isn't one is left out); `nil` without the parameter: everyone's
  defp slots(conn) do
    case conn.query_params["slots"] do
      text when is_binary(text) -> text |> String.split(",") |> Enum.flat_map(&slot/1)
      _none -> nil
    end
  end

  defp slot(text) do
    case text |> String.trim() |> Parsing.int_or_nil() do
      nil -> []
      slot -> [slot]
    end
  end

  defp filter(conn), do: conn |> text("q") |> String.trim() |> Text.take(@max_query)
  defp number(conn, name), do: conn |> text(name) |> Parsing.int_or_nil()

  defp text(conn, name) do
    case conn.query_params[name] do
      value when is_binary(value) -> value
      _none -> ""
    end
  end
end
