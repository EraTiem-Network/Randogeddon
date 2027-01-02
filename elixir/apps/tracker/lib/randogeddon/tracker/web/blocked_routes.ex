defmodule Randogeddon.Tracker.Web.BlockedRoutes do
  @moduledoc """
  What blocks a check, under a session's management but for its support too (`/api/sessions/{id}/manage/blocked`;
  Session-Managers, support and Administrators): `GET …/blocked?slot=&location=&checks=`, the chain of what blocks the
  slot's (its number) check (its name) as the session's logic works it out, by names, the checks' along it only with
  `checks=true`; `GET …/blocked/item?slot=&item=&checks=`, where the slot's item still lies and what blocks those
  checks; and `GET …/blocked/items?slot=`, the names of the items the slot can be asked about. 404 for no such session,
  slot, check or item; 409 for a finished session, and where its logic doesn't run or gives no answer. Each lookup of a
  check or an item goes to the tracker's log (who, the session, the slot, the check or item), nothing to the live feed;
  the items' names say nothing about where anything lies and aren't logged.

  With `nearest=true` only the nearest way is worked out and followed, much sooner (not with `full`): the rest of what
  is named has the note `SKIPPED` or no places.

  With `full=true` it is resolved fully, which can take minutes: one such lookup a session at a time
  (`Randogeddon.Tracker.Sessions.FullBlocked`). While it is worked out it is `202 Accepted` with how long so far and at
  most, once it is there the chain; 409 (`LOGIC_NO_ANSWER`) where it ended without one, and 409 (`BLOCKED_FULL_BUSY`)
  for another question while one runs, a normal lookup too (it would wait at the gateway until its time is up). Once
  asked it goes on, and is told, while the tracker isn't connected to the game server. The
  checks before it (404, a finished session, no logic) count each time; the log line is written once per person and
  lookup. `DELETE …/blocked` stops it, whoever started it: 204, also where none runs; the others who ask for it get 409
  (`BLOCKED_FULL_STOPPED`) once.
  """

  @behaviour Plug

  import Plug.Conn, only: [fetch_query_params: 1, send_resp: 3]

  require Logger

  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Sessions.FullBlocked
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveRounds
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.State.BlockedQuestions
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.ViewJson
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @type action :: :check | :item | :items | :stop

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, :stop) do
    Refusals.api_call(conn, fn ->
      {site, id, by} = {Site.of(conn), conn.path_params["id"], user(conn)}
      _live = LiveSessions.require!(site.live_sessions, id)
      stopped = FullBlocked.stop(site.full_blocked, id, to_string(by.id))
      :ok = if stopped, do: Logger.info("#{by.name} stopped the full lookup of #{id}"), else: :ok
      send_resp(conn, 204, "")
    end)
  end

  def call(conn, action) do
    Refusals.api_call(conn, fn ->
      conn = fetch_query_params(conn)
      site = Site.of(conn)
      id = conn.path_params["id"]
      live = LiveSessions.require!(site.live_sessions, id)
      slot = slot!(conn)
      :ok = if LiveSession.finished?(live), do: SessionProblemError.raise!(409, :session_finished), else: :ok
      answer(action, conn, %{site: site, id: id, slot: slot})
    end)
  end

  defp slot!(conn) do
    case Parsing.int_or_nil(conn.query_params["slot"]) do
      nil -> SessionProblemError.raise!(404, :no_slot, slot: text(conn, "slot"))
      slot -> slot
    end
  end

  defp answer(:items, conn, of) do
    names = read(of, &BlockedQuestions.blocked_item_names(&1, of.slot))
    Answers.json(conn, ViewJson.blocked_item_names(names))
  end

  defp answer(:check, conn, of) do
    name = text(conn, "location")
    request = read(of, &BlockedQuestions.blocked_question(&1, of.slot, name, how(conn)))
    {client, id} = {of.site.game_server, of.id}

    looked_up(conn, of, %{
      question: %{item: false, slot: of.slot, name: name},
      request: request,
      ask: fn -> GameServerClient.blocked(client, id, request) end,
      what: "what blocks #{Text.logged(name)} of slot #{of.slot} in #{of.id}",
      named: fn s, answer, checks -> ViewJson.blocked_step(Logic.blocked_step(s, answer, checks)) end
    })
  end

  defp answer(:item, conn, of) do
    name = text(conn, "item")
    request = read(of, &BlockedQuestions.blocked_item_question(&1, of.slot, name, how(conn)))
    {client, id} = {of.site.game_server, of.id}

    looked_up(conn, of, %{
      question: %{item: true, slot: of.slot, name: name},
      request: request,
      ask: fn -> GameServerClient.blocked_item(client, id, request) end,
      what: "where #{Text.logged(name)} of slot #{of.slot} lies in #{of.id}",
      named: fn s, found, checks -> ViewJson.blocked_item_step(Logic.blocked_item_step(s, of.slot, found, checks)) end
    })
  end

  defp how(conn) do
    cond do
      text(conn, "full") == "true" -> :full
      text(conn, "nearest") == "true" -> :nearest
      true -> :tree
    end
  end

  # The question of `lookup` asked, fully or not: by names, or that it is still being worked out
  defp looked_up(conn, of, lookup) do
    running = logic_running?(of.site.live_sessions, of.id) and (connected?(of) or known?(of, lookup))
    :ok = if running, do: :ok, else: SessionProblemError.raise!(409, :logic_not_running)
    asked = if lookup.request.full, do: fully(conn, of, lookup), else: {:done, at_once(conn, of, lookup)}

    case asked do
      {:done, answer} ->
        checks = text(conn, "checks") == "true"
        Answers.json(conn, read(of, &lookup.named.(&1, answer, checks)))

      {:working, seconds} ->
        Answers.json(conn, 202, working(seconds))
    end
  end

  # A normal lookup: not while the session's full one is worked out (the logic answers one question at a time)
  defp at_once(conn, of, lookup) do
    :ok =
      if FullBlocked.running?(of.site.full_blocked, of.id),
        do: SessionProblemError.raise!(409, :blocked_full_busy),
        else: :ok

    # A real check or item of a real slot (the question has it): what was looked up, by whom
    Logger.info("#{user(conn).name} looked up #{lookup.what}")

    case lookup.ask.() do
      nil -> SessionProblemError.raise!(409, :logic_no_answer)
      answer -> answer
    end
  end

  defp fully(conn, %{site: site, id: id}, lookup) do
    asking = %{question: lookup.question, asked: lookup.request, who: to_string(user(conn).id)}
    # They go to another process: only what they need of the site
    {sessions, client} = {site.live_sessions, site.game_server}

    jobs = %{
      start: lookup.ask,
      alive: fn -> logic_running?(sessions, id) end,
      stop: fn -> GameServerClient.stop_full(client, id) end,
      afterwards: fn -> LiveRounds.ask_held_back(sessions, id, client) end
    }

    case FullBlocked.ask(site.full_blocked, id, asking, jobs) do
      :busy -> SessionProblemError.raise!(409, :blocked_full_busy)
      :stopped -> SessionProblemError.raise!(409, :blocked_full_stopped)
      :no_answer -> SessionProblemError.raise!(409, :logic_no_answer)
      {:working, seconds, first} -> heard(conn, lookup, first, {:working, seconds})
      {:done, answer, first} -> heard(conn, lookup, first, {:done, answer})
    end
  end

  # Logged once per person and lookup
  defp heard(conn, lookup, first, told) do
    _ = if first, do: Logger.info("#{user(conn).name} looked up fully #{lookup.what}")
    told
  end

  @doc "A full lookup worked out for `seconds` so far, and how long it takes at most."
  @spec working(non_neg_integer()) :: %{optional(String.t()) => non_neg_integer()}
  def working(seconds), do: %{"seconds" => seconds, "most" => FullBlocked.most_seconds()}

  # Its logic runs, as the gateway said at its last look
  defp logic_running?(sessions, id) do
    live = LiveSessions.get(sessions, id)
    live != nil and not LiveSession.finished?(live) and match?(%{status: :running}, LiveSession.logic(live))
  end

  # Only connected does the tracker know what every slot has now: a question needs that as it is asked
  defp connected?(of), do: read(of, & &1.connected)

  # A full one asked before goes on without it
  defp known?(of, lookup),
    do: lookup.request.full and FullBlocked.known?(of.site.full_blocked, of.id, lookup.question)

  defp read(%{site: site, id: id}, fun), do: LiveViews.read(site.live_sessions, id, fun)

  defp user(conn), do: LoginGuards.logged_in(conn).user

  defp text(conn, name) do
    case conn.query_params[name] do
      value when is_binary(value) -> value
      _none -> ""
    end
  end
end
