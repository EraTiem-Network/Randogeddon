defmodule Randogeddon.Tracker.Web.PasswordResetRoutes do
  @moduledoc """
  A forgotten password, without a login (PasswordResetRoutes.kt, `Randogeddon.Tracker.Accounts.PasswordResets`):
  `POST /api/login/forgot` (the account's address, partly hidden), `POST /api/login/forgot/send` (its whole address,
  typed: a link goes there if it is the account's; always 204), `GET /api/login/reset/{token}` (whose the link is)
  and `POST /api/login/reset` (the new password; it doesn't log in). Rate-limited as the login; the cross-site guard
  takes the POSTs as it takes every API change. A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.ClientAddresses
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action), do: Refusals.api_call(conn, fn -> answer(action, conn, Site.context(conn)) end)

  defp answer(:forgot, conn, context) do
    Answers.with_body(conn, &Requests.forgot/1, fn conn, request ->
      Answers.json(conn, ViewJson.forgot_hint(PasswordResets.hint(context, request.account)))
    end)
  end

  defp answer(:send, conn, context) do
    client = ClientAddresses.key(conn)
    language = Refusals.language(conn)

    Answers.with_body(conn, &Requests.forgot_send/1, fn conn, request ->
      :ok = PasswordResets.ask(context, request.account, request.email, client, language)
      Answers.no_content(conn)
    end)
  end

  defp answer(:view, conn, context) do
    Answers.json(conn, ViewJson.reset_view(PasswordResets.view(context, conn.path_params["token"] || "")))
  end

  defp answer(:reset, conn, context) do
    Answers.with_body(conn, &Requests.reset/1, fn conn, request ->
      :ok = PasswordResets.reset(context, request.token, request.password)
      Answers.no_content(conn)
    end)
  end
end
