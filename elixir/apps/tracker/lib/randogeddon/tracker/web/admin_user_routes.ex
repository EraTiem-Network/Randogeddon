defmodule Randogeddon.Tracker.Web.AdminUserRoutes do
  @moduledoc """
  The accounts in the admin panel (under `/api/admin/users`, for Administrators whose login may act as one): the list,
  inviting (201 with the new account), another address, the link sent again, an account's own limit of running sessions,
  keeping an account out (a time-out or a suspension), letting it in again and deleting it, its avatar removed
  and kept from it. A path's `{user}` that isn't
  an account's ID is no account (404). A plug per action, as `Randogeddon.Tracker.Health`.
  """

  @behaviour Plug

  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.AccountService
  alias Randogeddon.Tracker.Accounts.Avatars
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Refusals
  alias Randogeddon.Tracker.Web.Requests
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  # An account's ID: hex digits in groups, small or capital letters
  @uuid ~r/\A[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}\z/

  @doc "The account of the path's `{user}`; `AccountProblemError` (404, `NO_ACCOUNT`) if it isn't an account's ID."
  @spec user_id(Plug.Conn.t()) :: String.t()
  def user_id(conn) do
    id = conn.path_params["user"] || ""

    if Regex.match?(@uuid, id),
      do: String.downcase(id),
      else: AccountProblemError.raise!(404, :no_account)
  end

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    Refusals.api_call(conn, fn -> answer(action, conn, Site.context(conn), LoginGuards.logged_in(conn).user) end)
  end

  defp answer(:list, conn, context, _by) do
    Answers.json(conn, Enum.map(AccountService.list(context), &ViewJson.admin_user/1))
  end

  defp answer(:invite, conn, context, by) do
    language = Refusals.language(conn)

    Answers.with_body(conn, &Requests.invite/1, fn conn, request ->
      account = AccountService.invite(context, request.email, request.suggested_name, by, language)
      Answers.json(conn, 201, ViewJson.admin_user(AccountService.listed(context, account.id)))
    end)
  end

  defp answer(:email, conn, context, _by) do
    id = user_id(conn)
    language = Refusals.language(conn)
    done(conn, &Requests.email/1, fn request -> AccountService.change_email(context, id, request.email, language) end)
  end

  defp answer(:resend, conn, context, _by) do
    :ok = AccountService.resend(context, user_id(conn), Refusals.language(conn))
    Answers.no_content(conn)
  end

  # How many running sessions of their own the account may have (`nil`: the default again)
  defp answer(:session_limit, conn, _context, by) do
    id = user_id(conn)
    done(conn, &Requests.session_limit/1, fn request -> AccountService.set_session_limit(id, request.limit, by) end)
  end

  # Keeping an account out, letting it in again, its avatar, deleting it: never an Administrator's
  defp answer(:block, conn, context, by) do
    id = user_id(conn)

    done(conn, &Requests.account_action/1, fn request ->
      AccountService.keep_out(context, id, request.time_out, request.reason, by)
    end)
  end

  defp answer(:unblock, conn, context, by) do
    :ok = AccountService.let_in(context, user_id(conn), by)
    Answers.no_content(conn)
  end

  defp answer(:remove_avatar, conn, context, by) do
    :ok = Avatars.take_away(context, user_id(conn), by)
    Answers.no_content(conn)
  end

  defp answer(:block_avatar, conn, context, by) do
    :ok = Avatars.block(context, user_id(conn), by)
    Answers.no_content(conn)
  end

  defp answer(:unblock_avatar, conn, _context, by) do
    :ok = Avatars.unblock(user_id(conn), by)
    Answers.no_content(conn)
  end

  defp answer(:delete, conn, context, by) do
    id = user_id(conn)
    done(conn, &Requests.account_action/1, fn request -> AccountService.remove(context, id, request.reason, by) end)
  end

  # The request's body by `decoder`, `work` with it, then 204
  defp done(conn, decoder, work) do
    Answers.with_body(conn, decoder, fn conn, request ->
      _ = work.(request)
      Answers.no_content(conn)
    end)
  end
end
