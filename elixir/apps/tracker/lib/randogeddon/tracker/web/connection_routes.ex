defmodule Randogeddon.Tracker.Web.ConnectionRoutes do
  @moduledoc """
  Where and with which passwords someone connects to a session, and the files their slots need (PastRoutes.kt's
  `connectionRoute` and `/files`), for its members (`LoginGuards`' `:session_member`), never by its share link:

    * `/connection`, also for the bridge (`/bridge/sessions/{id}/connection`, with a key, which never acts as an
      Administrator): the address players connect to and the slots of who asks
      (`Randogeddon.Tracker.Sessions.Connections`);
    * `/files` and `/files/{name}`: the seed's files of their slots (`Randogeddon.Tracker.Sessions.SlotDownloads`), one
      of them as a download.

  These answers are one person's: nothing of them is logged, and nobody keeps them (`Cache-Control: no-store`, as
  every answer of the API and of the bridge's routes, `Randogeddon.Tracker.Web.SecurityHeaders`).
  """

  @behaviour Plug

  import Plug.Conn, only: [put_resp_content_type: 3, send_resp: 3]

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.Connections
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SlotDownloads
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @type action :: :connection | :files | :file

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn ->
      site = Site.of(conn)
      live = LiveSessions.require!(site.live_sessions, conn.path_params["id"])
      answer(action, conn, site, live)
    end)
  end

  defp answer(:connection, conn, site, live) do
    slots = Connections.of(site.live_sessions, site.config, live, LoginGuards.actor(conn))
    Answers.json(conn, connection(Config.address_of(site.config, live.id), slots))
  end

  defp answer(:files, conn, site, live) do
    Answers.json(conn, slot_files(SlotDownloads.of(source(site), live, LoginGuards.actor(conn))))
  end

  defp answer(:file, conn, site, live) do
    name = conn.path_params["name"] || ""
    {file, bytes} = SlotDownloads.file(source(site), live, name, LoginGuards.actor(conn))

    conn
    |> Answers.attachment(file.name)
    |> put_resp_content_type("application/octet-stream", nil)
    |> send_resp(200, bytes)
  end

  defp source(site), do: %{client: site.game_server, sessions: site.live_sessions, spoilers: site.spoilers}

  @doc "Where the players of a session connect and `slots`, as `ApiJson` writes shared's `Connection`."
  @spec connection(String.t(), [Connections.my_slot()]) :: ApiJson.object()
  def connection(server, slots), do: %{"server" => server, "slots" => Enum.map(slots, &my_slot/1)}

  defp my_slot(slot) do
    %{
      "name" => slot.name,
      "game" => slot.game,
      "password" => slot.password,
      "hosted" => slot.hosted,
      "locked" => slot.locked,
      "tunnel" => slot.tunnel
    }
  end

  @doc "`files` as `ApiJson` writes shared's `SlotFiles`."
  @spec slot_files([SlotDownloads.file()]) :: ApiJson.object()
  def slot_files(files), do: %{"files" => Enum.map(files, &slot_file/1)}

  defp slot_file(file) do
    ApiJson.compact(%{
      "name" => file.name,
      "slot" => file.slot,
      "size" => file.size,
      "slotName" => file.slot_name,
      "game" => file.game
    })
  end
end
