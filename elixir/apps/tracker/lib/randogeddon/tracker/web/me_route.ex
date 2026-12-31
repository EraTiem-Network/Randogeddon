defmodule Randogeddon.Tracker.Web.MeRoute do
  @moduledoc """
  `GET /api/me` and `GET /bridge/me`: who is logged in, whether as an Administrator, the sessions they are a
  Session-Manager of, their choices (language, theme, font, time zone) and whether they may create sessions. An
  Administrator only as this login may act as one (`LoginGuards.actor/1`): the panel shows what the login can do.
  Whether they create sessions only for the app (`:me`); a bridge key creates nothing (`:bridge_me`).
  """

  @behaviour Plug

  alias Randogeddon.Core.Stores.AppSettings
  alias Randogeddon.Core.Stores.Avatars
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Web.Answers
  alias Randogeddon.Tracker.Web.LoginGuards
  alias Randogeddon.Tracker.Web.Site
  alias Randogeddon.Tracker.Web.ViewJson

  # The setting of the default limit of running sessions per account, and its default
  @sessions_per_user "sessions_per_user"
  @default_sessions_per_user 1

  @impl Plug
  @spec init(atom()) :: atom()
  def init(action), do: action

  @impl Plug
  @spec call(Plug.Conn.t(), atom()) :: Plug.Conn.t()
  def call(conn, action) do
    user = LoginGuards.actor(conn)
    account = LoginGuards.logged_in(conn).user
    creates = user.administrator or (action == :me and creates_sessions?(account))
    manages = Site.context(conn).managed_by.(user.id)
    Answers.json(conn, ViewJson.me(fields(user, manages, creates, Avatars.hash_of(user.id))))
  end

  @doc """
  `Me`'s fields of `user` (as their login acts), who manages `manages`, may create sessions or not and has the `avatar`
  of this hash.
  """
  @spec fields(User.t(), [String.t()], boolean(), String.t() | nil) :: map()
  def fields(%User{} = user, manages, creates_sessions, avatar \\ nil) do
    %{
      id: user.id,
      name: user.name,
      administrator: user.administrator,
      manages: manages,
      language: Preferences.language(user.language),
      theme: Preferences.theme(user.theme),
      theme_mode: Preferences.theme_mode(user.theme_mode),
      font: if(Preferences.valid_font?(user.font), do: user.font),
      font_scope: Preferences.font_scope(user.font_scope),
      creates_sessions: creates_sessions,
      time_zone: user.time_zone,
      avatar: avatar
    }
  end

  # An Administrator's account has no limit; else its own number or the default
  defp creates_sessions?(%User{administrator: true}), do: true
  defp creates_sessions?(%User{session_limit: limit}) when is_integer(limit), do: limit > 0
  defp creates_sessions?(_account), do: default_limit() > 0

  @doc "The key of the setting `default_limit/0` reads."
  @spec sessions_per_user_key() :: String.t()
  def sessions_per_user_key, do: @sessions_per_user

  @doc "The default limit of running sessions for accounts without their own (the setting; 1 without it)."
  @spec default_limit() :: integer()
  def default_limit do
    with text when is_binary(text) <- AppSettings.get(@sessions_per_user),
         {limit, ""} <- Integer.parse(text) do
      limit
    else
      _none -> @default_sessions_per_user
    end
  end
end
