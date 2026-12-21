defmodule Randogeddon.Tracker.Web.LoginGuards do
  @moduledoc """
  Who may reach a route (LoginGuards.kt), as plugs in the router's pipelines:

    * `:require_login`: a valid login cookie (401 `NOT_LOGGED_IN` otherwise, a bridge key set as the cookie too);
    * `:bridge_key`: a bridge key that hasn't ended or expired (`Authorization: Bearer …`; 401 `BRIDGE_KEY_GONE`);
    * `:administrator`: an Administrator whose login may act as one (403 with why otherwise), inside `:require_login`;
    * `:session_member`: a session's players and those who see it (`.../{id}/...`; 403), inside `:require_login`;
    * `{:session_role, roles}`: those with one of `roles` (codes) in the session, and Administrators whose login may
      act as one (403), inside `:require_login`.

  Who passed is the request's (`logged_in/1`, `actor/1`); their part in the path's session too (`session_role/1`).
  What is asked about a login is the site's `Randogeddon.Tracker.Web.LoginCheck`.
  """

  @behaviour Plug

  alias Plug.Conn
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Web.CrossSite
  alias Randogeddon.Tracker.Web.LoginCheck
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Site

  @typedoc """
  The logged-in user of a request that passed (LoginGuards.kt's `LoggedIn`): `strong`, this login may act as an
  Administrator (through single sign-on, or with two-factor login where `ADMIN_PASSWORD_LOGIN` allows it); never a
  bridge key.
  """
  @type logged_in :: %{user: User.t(), strong: boolean()}

  @type guard :: :require_login | :bridge_key | :administrator | :session_member | {:session_role, [String.t()]}

  @doc "The logged-in user of a request that passed `:require_login` or `:bridge_key`."
  @spec logged_in(Conn.t()) :: logged_in()
  def logged_in(%Plug.Conn{private: %{logged_in: logged_in}}), do: logged_in

  @doc "Whether someone passed `:require_login` or `:bridge_key`."
  @spec logged_in?(Conn.t()) :: boolean()
  def logged_in?(conn), do: Map.has_key?(conn.private, :logged_in)

  @doc """
  Who a request acts as: the logged-in user, as an Administrator only with a login that may be one (LoginGuards.kt's
  `actor`). The account's own settings go by `logged_in/1`.
  """
  @spec actor(Conn.t()) :: User.t()
  def actor(conn) do
    case logged_in(conn) do
      %{user: %User{administrator: true} = user, strong: false} -> %{user | administrator: false}
      %{user: user} -> user
    end
  end

  @doc "`user` as their login acts (`actor/1`'s rule) by `logins`."
  @spec actor_of(LoginCheck.t(), User.t()) :: User.t()
  def actor_of(%LoginCheck{} = logins, %User{} = user) do
    if user.administrator and logins.administrator_problem.(user) != nil, do: %{user | administrator: false}, else: user
  end

  @doc "The caller's part in the path's session (a role's code), as `:session_member` or `:session_role` found it."
  @spec session_role(Conn.t()) :: String.t() | nil
  def session_role(conn), do: conn.private[:session_role]

  @doc "The bridge key a request carries (`Authorization: Bearer <key>`)."
  @spec bridge_key(Conn.t()) :: String.t() | nil
  def bridge_key(conn) do
    case Conn.get_req_header(conn, "authorization") do
      ["Bearer " <> key | _rest] -> String.trim(key)
      _none -> nil
    end
  end

  @impl Plug
  @spec init(guard()) :: guard()
  def init(guard), do: guard

  @impl Plug
  @spec call(Conn.t(), guard()) :: Conn.t()
  def call(%Plug.Conn{halted: true} = conn, _guard), do: conn
  def call(conn, :require_login), do: require_login(conn, Site.of(conn).logins)
  def call(conn, :bridge_key), do: require_bridge_key(conn, Site.of(conn))
  def call(conn, guard), do: if(logged_in?(conn), do: inside(conn, guard, Site.of(conn).logins), else: conn)

  defp require_login(conn, logins) do
    bridge = LoginService.method(:bridge)

    case CrossSite.session_token(conn) && logins.user_of.(CrossSite.session_token(conn)) do
      %User{login_method: ^bridge} -> Refusals.refuse(conn, 401, :not_logged_in, [])
      %User{} = user -> pass(conn, user, logins.administrator_problem.(user) == nil)
      nil -> Refusals.refuse(conn, 401, :not_logged_in, [])
    end
  end

  defp require_bridge_key(conn, %Site{} = site) do
    case bridge_key(conn) && site.bridge_user_of.(bridge_key(conn)) do
      %User{} = user -> pass(conn, user, false)
      nil -> Refusals.refuse(conn, 401, :bridge_key_gone, [])
    end
  end

  defp pass(conn, user, strong), do: Conn.put_private(conn, :logged_in, %{user: user, strong: strong})

  defp inside(conn, :administrator, logins) do
    case logins.administrator_problem.(logged_in(conn).user) do
      nil -> conn
      problem -> Refusals.refuse(conn, 403, problem)
    end
  end

  defp inside(conn, :session_member, logins) do
    me = actor(conn)
    id = conn.path_params["id"] || ""

    if logins.may_see.(me, id),
      do: with_role(conn, logins.role_in.(me, id)),
      else: Refusals.refuse(conn, 403, not_member(logins, logged_in(conn).user, me, id))
  end

  defp inside(conn, {:session_role, roles}, logins) do
    user = logged_in(conn).user
    role = logins.role_in.(user, conn.path_params["id"] || "")
    conn = with_role(conn, role)
    if role in roles, do: conn, else: role_refusal(conn, logins.administrator_problem.(user), user, roles)
  end

  # An Administrator whose login may not act as one is told why, like on the admin routes; everyone else that they
  # have no part in it
  defp not_member(logins, account, me, id) do
    (account.administrator && logins.administrator_problem.(account)) || Refusal.of(:not_part, name: me.name, id: id)
  end

  defp role_refusal(conn, nil, _user, _roles), do: conn
  defp role_refusal(conn, problem, %User{administrator: true}, _roles), do: Refusals.refuse(conn, 403, problem)

  defp role_refusal(conn, _problem, _user, roles),
    do: Refusals.refuse(conn, 403, :only_roles, roles: Enum.join(roles, ","))

  defp with_role(conn, nil), do: conn
  defp with_role(conn, role), do: Conn.put_private(conn, :session_role, role)
end
