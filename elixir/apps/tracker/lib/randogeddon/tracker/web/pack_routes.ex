defmodule Randogeddon.Tracker.Web.PackRoutes do
  @moduledoc """
  A slot's map from the tracker pack in use for its game, under a session's routes, for its members, and its share
  link's (`/api/watch/{token}`, behind a rate limit): the map with the pack's item layouts (`GET …/player/{slot}/pack`;
  404, `NO_TRACKER_PACK`, when its game has none), that map's images (`…/pack/maps/{n}`) and the item image sheets
  (`…/pack/items/{n}`), each by its index only, and the pack's own logic for the slot from the gateway's PopTracker
  (`…/pack/logic`): for a finished session as for a game server that doesn't run; for a slot still locked `SLOT_LOCKED`,
  the gateway not asked. With `?items=true` the logic comes with the items' states: a running PopTracker's now, else the
  slot's last known ones (none for a slot still locked).

  By a share link the pack's logic is asked as the tracker's background round asks it: a visitor never takes the place
  of a PopTracker that someone logged in looks at.

  A slot (or an image) that isn't a number is answered with 400 and no body, no such session, share link or slot with
  404 and no body.
  """

  @behaviour Plug

  import Plug.Conn, only: [fetch_query_params: 1, send_resp: 3]

  alias Randogeddon.Core.Parsing
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.PackFiles
  alias Randogeddon.Tracker.Sessions.PackLogics
  alias Randogeddon.Tracker.Sessions.PackViews
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.Images
  alias Randogeddon.Tracker.Web.LiveRoutes
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @type action :: :map | :logic | :map_image | :sheet

  @impl Plug
  @spec init(action() | {:watch, action()}) :: {:member | :watch, action()}
  def init({:watch, action}), do: {:watch, action}
  def init(action), do: {:member, action}

  @impl Plug
  @spec call(Plug.Conn.t(), {:member | :watch, action()}) :: Plug.Conn.t()
  def call(conn, {by, action}) do
    Refusals.api_call(conn, fn ->
      site = Site.of(conn)
      answer(action, conn, %{by: by, site: site, live: live(by, conn, site.live_sessions)})
    end)
  end

  defp live(:member, conn, sessions), do: LiveSessions.get(sessions, conn.path_params["id"])
  defp live(:watch, conn, sessions), do: LiveRoutes.shared(conn, sessions)

  defp answer(:map, conn, of) do
    with_pack(conn, of, :whole, fn slot, locations, pack ->
      sheet_of = &image_path(conn, of, slot, "items/#{&1}")
      image_of = &image_path(conn, of, slot, "maps/#{&1}")
      Answers.json(conn, PackViews.slot_pack_map(pack, locations.names, sheet_of, image_of))
    end)
  end

  defp answer(:logic, conn, of) do
    with_pack(conn, of, :logic, fn slot, locations, pack ->
      items = fetch_query_params(conn).query_params["items"] == "true"
      Answers.json(conn, logic(of, slot, locations, pack, items))
    end)
  end

  defp answer(:map_image, conn, of), do: image(conn, of, :maps)
  defp answer(:sheet, conn, of), do: image(conn, of, :sheets)

  # No PopTracker runs for a finished session: the last items known, if asked for (from its archive)
  defp logic(_of, _slot, %{finished: true} = locations, pack, items) do
    stopped = PackViews.status(:server_not_running)
    if items, do: PackViews.with_last_items(stopped, unlocked_items(locations), pack), else: stopped
  end

  # Not asked for a slot still locked: no PopTracker is started for it, also not by a viewer
  defp logic(_of, _slot, %{locked: true}, _pack, _items), do: PackViews.status(:slot_locked)

  defp logic(of, slot, locations, pack, items) do
    report = PackLogics.report(of.site.pack_logics, of.live.id, slot, of.by == :watch)
    PackViews.logic(report, pack, %{names: locations.names, items: items, last: locations.items})
  end

  defp unlocked_items(%{locked: true}), do: nil
  defp unlocked_items(%{items: items}), do: items

  defp image(conn, of, kind) do
    case {number(conn, "slot"), number(conn, "n")} do
      {slot, index} when is_integer(slot) and is_integer(index) ->
        with_locations(conn, of, slot, &image_of(conn, of.site, kind, index, &1.game))

      _no_number ->
        Answers.bad_request(conn)
    end
  end

  defp image_of(conn, site, kind, index, game) do
    case PackFiles.image(site.files, game, kind, index) do
      nil -> no_pack(conn)
      image -> Images.answer(conn, image)
    end
  end

  # `answer` with the path's slot, what it has of its game, and as much of the pack in use for that as `part` says
  defp with_pack(conn, of, part, answer) do
    case number(conn, "slot") do
      nil -> Answers.bad_request(conn)
      slot -> with_locations(conn, of, slot, &of_game(conn, of.site, part, {slot, &1}, answer))
    end
  end

  defp of_game(conn, site, part, {slot, locations}, answer) do
    case PackFiles.of_game(site.files, locations.game, part) do
      nil -> no_pack(conn)
      pack -> answer.(slot, locations, pack)
    end
  end

  defp with_locations(conn, %{site: site, live: live}, slot, answer) do
    case live && PackViews.locations(site.live_sessions, live, slot) do
      nil -> send_resp(conn, 404, "")
      locations -> answer.(locations)
    end
  end

  defp number(conn, name), do: Parsing.int_or_nil(conn.path_params[name])
  defp no_pack(conn), do: Refusals.refuse(conn, 404, :no_tracker_pack, [])

  # Where an image of the slot's pack is, relative to the page
  defp image_path(conn, of, slot, image) do
    under = if of.by == :watch, do: "watch/#{segment(conn, "token")}", else: "sessions/#{segment(conn, "id")}"
    "api/#{under}/player/#{slot}/pack/#{image}"
  end

  defp segment(conn, name), do: URI.encode(conn.path_params[name], &URI.char_unreserved?/1)
end
