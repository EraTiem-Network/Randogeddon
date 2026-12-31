defmodule Randogeddon.Tracker.Web.AvatarRoutes do
  @moduledoc """
  The avatars (`Randogeddon.Tracker.Accounts.Avatars`), each at the path of its hash, so a new picture is a new path;
  the answers that name people carry that hash. One's own: `POST` and `DELETE /api/account/avatar`. A picture: for
  everyone logged in (`GET /api/avatars/{hash}`; they see every account's name too), and by a share link only those of
  its session's players (`GET /api/watch/{token}/avatars/{hash}`). A browser keeps it and asks again by its ETag, so one
  taken away is gone at its next look.
  """

  @behaviour Plug

  alias Randogeddon.Core.Stores.Avatars, as: Store
  alias Randogeddon.Tracker.Accounts.Avatars
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.Images
  alias Randogeddon.Tracker.Web.LiveRoutes
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.RateLimits
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  @type action :: :upload | :remove | :image | :watch_image

  @impl Plug
  @spec init(action()) :: action()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), action()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn) end)

  defp answer(:upload, conn) do
    user = LoginGuards.logged_in(conn).user
    limits = Site.of(conn).rate_limits
    take = fn -> match?({:ok, _limit, _left, _reset}, RateLimits.take(limits, :avatar, user.id)) end

    Answers.with_body(conn, &Requests.avatar/1, fn conn, request ->
      Answers.json(conn, ViewJson.avatar(Avatars.upload(Site.context(conn), user, request.base64, take)))
    end)
  end

  defp answer(:remove, conn) do
    :ok = Avatars.remove(Site.context(conn), LoginGuards.logged_in(conn).user)
    Answers.no_content(conn)
  end

  defp answer(:image, conn), do: picture(conn, conn.path_params["hash"])

  defp answer(:watch_image, conn) do
    hash = conn.path_params["hash"]
    live = LiveRoutes.shared(conn, Site.of(conn).live_sessions)
    setup = live && live.setup

    if setup != nil and Enum.any?(setup.avatars, fn {id, own} -> own == hash and is_map_key(setup.members, id) end),
      do: picture(conn, hash),
      else: Refusals.refuse(conn, 404, :no_avatar, [])
  end

  defp picture(conn, hash) do
    case Regex.match?(~r/\A[0-9a-f]{32}\z/, hash) && Store.image(hash) do
      %{bytes: _bytes} = image -> Images.answer(conn, image)
      _none -> Refusals.refuse(conn, 404, :no_avatar, [])
    end
  end
end
