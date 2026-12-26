defmodule Randogeddon.Tracker.Web.PackRoutes do
  @moduledoc """
  A slot's map from the tracker pack in use for its game (TrackerPackRoutes.kt), under a session's routes, for its
  members: the map with the pack's item layouts (`GET …/player/{slot}/pack`; 404, `NO_TRACKER_PACK`, when its game has
  none), that map's images (`…/pack/maps/{n}`) and the item image sheets (`…/pack/items/{n}`), each by its index only,
  and the pack's own logic for the slot from the gateway's PopTracker (`…/pack/logic`): for a finished session as for a
  game server that doesn't run; for a slot still locked `SLOT_LOCKED`, the gateway not asked. With `?items=true` the
  logic comes with the items' states: a running PopTracker's now, else the slot's last known ones (none for a slot still
  locked).

  As in Kotlin a slot (or an image) that isn't a number is answered with 400 and no body, no such session or slot with
  404 and no body; the share link has none of these routes.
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
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @type action :: :map | :logic | :map_image | :sheet

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn, Site.of(conn)) end)

  defp answer(:map, conn, site) do
    with_pack(conn, site, :whole, fn slot, locations, pack ->
      id = conn.path_params["id"]
      sheet_of = &image_path(id, slot, "items", &1)
      Answers.json(conn, PackViews.slot_pack_map(pack, locations.names, sheet_of, &image_path(id, slot, "maps", &1)))
    end)
  end

  defp answer(:logic, conn, site) do
    with_pack(conn, site, :logic, fn slot, locations, pack ->
      items = fetch_query_params(conn).query_params["items"] == "true"
      Answers.json(conn, logic(site, {conn.path_params["id"], slot}, locations, pack, items))
    end)
  end

  defp answer(:map_image, conn, site), do: image(conn, site, :maps)
  defp answer(:sheet, conn, site), do: image(conn, site, :sheets)

  # No PopTracker runs for a finished session: the last items known, if asked for (from its archive)
  defp logic(_site, _of, %{finished: true} = locations, pack, items) do
    stopped = PackViews.status(:server_not_running)
    if items, do: PackViews.with_last_items(stopped, unlocked_items(locations), pack), else: stopped
  end

  # Not asked for a slot still locked: no PopTracker is started for it, also not by a viewer
  defp logic(_site, _of, %{locked: true}, _pack, _items), do: PackViews.status(:slot_locked)

  defp logic(site, {id, slot}, locations, pack, items) do
    report = PackLogics.report(site.pack_logics, id, slot)
    PackViews.logic(report, pack, %{names: locations.names, items: items, last: locations.items})
  end

  defp unlocked_items(%{locked: true}), do: nil
  defp unlocked_items(%{items: items}), do: items

  defp image(conn, site, kind) do
    case {number(conn, "slot"), number(conn, "n")} do
      {slot, index} when is_integer(slot) and is_integer(index) ->
        with_locations(conn, site, slot, &image_of(conn, site, kind, index, &1.game))

      _no_number ->
        Answers.bad_request(conn)
    end
  end

  defp image_of(conn, site, kind, index, game) do
    case PackFiles.image(packs(site), game, kind, index) do
      nil -> no_pack(conn)
      image -> Images.answer(conn, image)
    end
  end

  # `answer` with the path's slot, what it has of its game, and as much of the pack in use for that as `part` says
  defp with_pack(conn, site, part, answer) do
    case number(conn, "slot") do
      nil -> Answers.bad_request(conn)
      slot -> with_locations(conn, site, slot, &of_game(conn, site, part, {slot, &1}, answer))
    end
  end

  defp of_game(conn, site, part, {slot, locations}, answer) do
    case PackFiles.of_game(packs(site), locations.game, part) do
      nil -> no_pack(conn)
      pack -> answer.(slot, locations, pack)
    end
  end

  defp with_locations(conn, site, slot, answer) do
    live = LiveSessions.get(site.live_sessions, conn.path_params["id"])

    case live && PackViews.locations(site.live_sessions, live, slot) do
      nil -> send_resp(conn, 404, "")
      locations -> answer.(locations)
    end
  end

  defp packs(site), do: PackFiles.in_data(site.files, site.config.data_dir)
  defp number(conn, name), do: Parsing.int_or_nil(conn.path_params[name])
  defp no_pack(conn), do: Refusals.refuse(conn, 404, :no_tracker_pack, [])

  # Where an image of the slot's pack is, relative to the page
  defp image_path(id, slot, kind, index),
    do: "api/sessions/#{URI.encode(id, &URI.char_unreserved?/1)}/player/#{slot}/pack/#{kind}/#{index}"
end
