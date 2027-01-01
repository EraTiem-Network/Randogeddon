defmodule Randogeddon.Tracker.Web.ViewJson do
  @moduledoc """
  The answers of the login, account, bridge key, admin user and session people routes as the web app reads them: names
  in camelCase, a `nil` left out, every default written, enums by their names (`2w`, `de`, `code`). Each gives the
  object as a map for `Randogeddon.Tracker.Web.Answers.json/3`.
  """

  alias Randogeddon.Core.ApiJson
  alias Randogeddon.Tracker.Accounts.Views.AccountBlock
  alias Randogeddon.Tracker.Accounts.Views.AccountView
  alias Randogeddon.Tracker.Accounts.Views.AdminUser
  alias Randogeddon.Tracker.Accounts.Views.BridgeKey
  alias Randogeddon.Tracker.Accounts.Views.BridgeKeyView
  alias Randogeddon.Tracker.Accounts.Views.InvitationInfo
  alias Randogeddon.Tracker.Accounts.Views.ResetView
  alias Randogeddon.Tracker.Accounts.Views.TotpSetup
  alias Randogeddon.Tracker.Sessions.Views.SessionPeople
  alias Randogeddon.Tracker.Sessions.Views.SessionPerson
  alias Randogeddon.Tracker.Sessions.Views.ShareLinkView
  alias Randogeddon.Tracker.Sessions.Views.UserRef

  @type object :: ApiJson.object()

  @doc "`GET /api/account`."
  @spec account_view(AccountView.t()) :: object()
  def account_view(%AccountView{} = view) do
    ApiJson.compact(%{
      "id" => view.id,
      "name" => view.name,
      "email" => view.email,
      "pendingEmail" => view.pending_email,
      "autoDelete" => view.auto_delete,
      "deletesAt" => view.deletes_at,
      "administrator" => view.administrator,
      "twoFactor" => view.two_factor,
      "recoveryCodesLeft" => view.recovery_codes_left,
      "singleSignOn" => view.single_sign_on,
      "singleSignOnAccount" => view.single_sign_on_account,
      "language" => view.language,
      "theme" => view.theme,
      "themeMode" => view.theme_mode,
      "font" => view.font,
      "fontScope" => view.font_scope,
      "avatar" => view.avatar,
      "avatarUpload" => view.avatar_upload
    })
  end

  @doc "`GET /api/admin/users`: one account (`AdminUser`)."
  @spec admin_user(AdminUser.t()) :: object()
  def admin_user(%AdminUser{} = user) do
    ApiJson.compact(%{
      "id" => user.id,
      "name" => user.name,
      "email" => user.email,
      "state" => user.state,
      "administrator" => user.administrator,
      "sessions" => user.sessions,
      "createdAt" => user.created_at,
      "invitationExpiresAt" => user.invitation_expires_at,
      "block" => user.block && account_block(user.block),
      "sessionLimit" => user.session_limit,
      "sessionsRunning" => user.sessions_running,
      "autoDelete" => user.auto_delete,
      "deletesAt" => user.deletes_at,
      "password" => user.password,
      "singleSignOn" => user.single_sign_on,
      "provider" => user.provider,
      "emailVerified" => user.email_verified,
      "twoFactor" => user.two_factor,
      "language" => user.language,
      "avatar" => user.avatar,
      "avatarBlock" => user.avatar_block && %{"since" => user.avatar_block.since, "by" => user.avatar_block.by}
    })
  end

  @doc "An account kept out."
  @spec account_block(AccountBlock.t()) :: object()
  def account_block(%AccountBlock{} = block) do
    ApiJson.compact(%{"since" => block.since, "until" => block.until, "reason" => block.reason, "by" => block.by})
  end

  @doc """
  `GET /api/invitations/{token}`: why it doesn't work worded by `problem` (the routes word it in the request's
  language), its code by its name.
  """
  @spec invitation_info(InvitationInfo.t()) :: object()
  def invitation_info(%InvitationInfo{} = info) do
    ApiJson.compact(%{
      "valid" => info.valid,
      "email" => info.email,
      "suggestedName" => info.suggested_name,
      "sessions" => Enum.map(info.sessions, &ApiJson.compact(%{"id" => &1.id, "by" => &1.by})),
      "problem" => info.problem,
      "code" => info.code && info.code |> Atom.to_string() |> String.upcase()
    })
  end

  @doc "`POST /api/account/avatar`: the new avatar, by its hash."
  @spec avatar(String.t()) :: object()
  def avatar(hash), do: %{"avatar" => hash}

  @doc "A new TOTP secret (`TotpSetup`)."
  @spec totp_setup(TotpSetup.t()) :: object()
  def totp_setup(%TotpSetup{} = setup) do
    %{"secret" => setup.secret, "uri" => setup.uri, "svg" => setup.svg, "rows" => setup.rows}
  end

  @doc "The recovery codes, shown only this once."
  @spec recovery_codes([String.t()]) :: object()
  def recovery_codes(codes), do: %{"codes" => codes}

  @doc "What comes after the password (`LoginStep`): `code` or `setup`, with the pending login's token."
  @spec login_step(:code | :setup, String.t()) :: object()
  def login_step(next, pending), do: %{"next" => Atom.to_string(next), "pending" => pending}

  @doc "`GET /api/login/options` (`LoginOptions`)."
  @spec login_options(String.t() | nil, boolean()) :: object()
  def login_options(single_sign_on, password_reset) do
    ApiJson.compact(%{"singleSignOn" => single_sign_on, "passwordReset" => password_reset})
  end

  @doc "A new bridge key, shown once (`BridgeKey`)."
  @spec bridge_key(BridgeKey.t()) :: object()
  def bridge_key(%BridgeKey{} = key), do: %{"key" => key.key, "expiresAt" => key.expires_at}

  @doc "One of a user's bridge keys."
  @spec bridge_key_view(BridgeKeyView.t()) :: object()
  def bridge_key_view(%BridgeKeyView{} = key) do
    ApiJson.compact(%{
      "id" => key.id,
      "createdAt" => key.created_at,
      "expiresAt" => key.expires_at,
      "lastUsedAt" => key.last_used_at
    })
  end

  @doc "What a password reset link shows."
  @spec reset_view(ResetView.t()) :: object()
  def reset_view(%ResetView{} = view), do: %{"name" => view.name}

  @doc "The answer to a forgotten password's first step."
  @spec forgot_hint(String.t()) :: object()
  def forgot_hint(address), do: %{"address" => address}

  @doc "An address: the one a confirmation link made the account's."
  @spec email(String.t()) :: object()
  def email(address), do: %{"email" => address}

  @doc """
  `GET /api/me` and `/bridge/me` (`Me`): `fields` by their names here (`id`, `name`, `administrator`, `manages`,
  `language`, `theme`, `theme_mode`, `font`, `font_scope`, `creates_sessions`, `time_zone`, `avatar`).
  """
  @spec me(map()) :: object()
  def me(fields) do
    ApiJson.compact(%{
      "id" => fields.id,
      "name" => fields.name,
      "administrator" => fields.administrator,
      "manages" => fields.manages,
      "language" => fields.language,
      "theme" => fields.theme,
      "themeMode" => fields.theme_mode,
      "font" => fields.font,
      "fontScope" => fields.font_scope,
      "createsSessions" => fields.creates_sessions,
      "timeZone" => fields.time_zone,
      "avatar" => fields.avatar
    })
  end

  @doc "One person of a session."
  @spec session_person(SessionPerson.t()) :: object()
  def session_person(%SessionPerson{} = person) do
    ApiJson.compact(%{
      "id" => person.id,
      "name" => person.name,
      "role" => person.role,
      "slots" => person.slots,
      "deleted" => person.deleted,
      "avatar" => person.avatar
    })
  end

  @doc "`GET /api/sessions/{id}/people` and `.../watchers`."
  @spec session_people(SessionPeople.t()) :: object()
  def session_people(%SessionPeople{} = people) do
    ApiJson.compact(%{
      "people" => Enum.map(people.people, &session_person/1),
      "you" => people.you,
      "mayLeave" => people.may_leave
    })
  end

  @doc "An account to pick, or the one just invited (`UserRef`)."
  @spec user_ref(UserRef.t()) :: object()
  def user_ref(%UserRef{} = ref), do: ApiJson.compact(%{"id" => ref.id, "name" => ref.name, "email" => ref.email})

  @doc "`GET/POST /api/sessions/{id}/share`."
  @spec share_link_view(ShareLinkView.t()) :: object()
  def share_link_view(%ShareLinkView{} = view) do
    ApiJson.compact(%{
      "on" => view.on,
      "createdBy" => view.created_by,
      "createdAt" => view.created_at,
      "token" => view.token
    })
  end
end
