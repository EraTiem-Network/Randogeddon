defmodule Randogeddon.Tracker.Accounts.AccountService do
  @moduledoc """
  The accounts as people get them: an Administrator invites them by e-mail (they get a link), they choose their name,
  password and deletion period on the sign-up page. Until then an Administrator can send the link again, or to another
  address. Their own settings; the admin panel's list and what an Administrator does to an account (keep it out, let it
  in, delete it, its own session limit).

  A step that is refused raises `AccountProblemError` (its status and `Refusal`). `language`: the mails' (`"en"`,
  `"de"`).
  """

  require Logger

  alias Randogeddon.Core.Stores.Avatars
  alias Randogeddon.Core.Stores.EmailChanges
  alias Randogeddon.Core.Stores.Invitations
  alias Randogeddon.Core.Stores.SessionDrafts
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.Account
  alias Randogeddon.Core.Stores.Users.Block
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountCleanup
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.AccountRules
  alias Randogeddon.Tracker.Accounts.AutoDelete
  alias Randogeddon.Tracker.Accounts.Context
  alias Randogeddon.Tracker.Accounts.EmailAddresses
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.MailLimits
  alias Randogeddon.Tracker.Accounts.Mails
  alias Randogeddon.Tracker.Accounts.PasswordHasher
  alias Randogeddon.Tracker.Accounts.PasswordRules
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.Preferences
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Accounts.TimeZones
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Accounts.TwoFactor
  alias Randogeddon.Tracker.Accounts.Views
  alias Randogeddon.Tracker.Accounts.Views.AccountBlock
  alias Randogeddon.Tracker.Accounts.Views.AccountView
  alias Randogeddon.Tracker.Accounts.Views.AdminUser
  alias Randogeddon.Tracker.Accounts.Views.InvitationInfo
  alias Randogeddon.Tracker.Config.Oidc
  alias Randogeddon.Tracker.Sessions.Drafts

  @day_ms 24 * 60 * 60 * 1000

  # How long an invitation link works, and the confirmation link of a new e-mail address
  @invitation_valid_days 7
  @email_confirmation_valid_days 2

  # How many running sessions an account may have as its own limit at most
  @max_sessions_per_user 20

  # How long a time-out lasts, by its code
  @time_outs %{
    "1h" => 1,
    "3h" => 3,
    "6h" => 6,
    "12h" => 12,
    "1d" => 24,
    "2d" => 48,
    "3d" => 72,
    "7d" => 168,
    "14d" => 336,
    "30d" => 720
  }

  @doc "How many days an invitation link works."
  @spec invitation_valid_days() :: pos_integer()
  def invitation_valid_days, do: @invitation_valid_days

  @doc "How many days the confirmation link of a new address works."
  @spec email_confirmation_valid_days() :: pos_integer()
  def email_confirmation_valid_days, do: @email_confirmation_valid_days

  @doc "The most running sessions an account's own limit allows."
  @spec max_sessions_per_user() :: pos_integer()
  def max_sessions_per_user, do: @max_sessions_per_user

  @doc "The time-outs' codes (`1h` … `30d`)."
  @spec time_out_codes() :: [String.t()]
  def time_out_codes, do: Map.keys(@time_outs)

  @doc "How many hours the time-out `code` (`1h` … `30d`) lasts; `nil` for none of them."
  @spec time_out_hours(String.t() | nil) :: pos_integer() | nil
  def time_out_hours(code), do: Map.get(@time_outs, code)

  @doc """
  Invites `email` by `by`; `suggested_name` is prefilled on the sign-up page. The mail goes out before this returns.
  An address with an account is refused: with who has it (for Administrators), or with `existing` (for everyone else,
  who picks people by name and doesn't learn their addresses; so each of their tries counts towards their mails, a
  refused one too, and nobody tries address after address). If their mail can't be sent, the invited account goes
  again, so they can try once more; an Administrator's stays, for *Send again*.
  """
  @spec invite(Context.t(), String.t(), String.t() | nil, User.t(), String.t(), Refusal.t() | nil) :: Account.t()
  def invite(%Context{} = context, email, suggested_name, %User{} = by, language, existing \\ nil) do
    address = address!(email)
    if existing, do: MailLimits.count(context.mail_limits, by.id)
    :ok = refuse_taken(address, existing)
    suggested = if suggested_name, do: String.trim(suggested_name)
    suggested = if suggested == "", do: nil, else: suggested
    if suggested, do: name_ok!(suggested)
    if existing == nil, do: MailLimits.count(context.mail_limits, by.id)
    account = Users.invite(address)
    Logger.info("#{by.name} invites someone (account #{account.id})")

    try do
      send_invitation(context, account.id, address, suggested, language)
    rescue
      problem in AccountProblemError ->
        if existing, do: take_back(account.id)
        reraise problem, __STACKTRACE__
    end

    account
  end

  defp refuse_taken(address, existing) do
    case Users.account_by_email(address) do
      nil -> :ok
      _account when existing != nil -> AccountProblemError.raise!(409, existing)
      %Account{signed_up_at: nil} -> AccountProblemError.raise!(409, :address_invited, address: address)
      account -> AccountProblemError.raise!(409, :address_of, address: address, name: account.name)
    end
  end

  defp take_back(id) do
    :ok = Users.delete(id)
    Logger.info("The invitation of account #{id} wasn't sent: the account is gone again")
  rescue
    error -> Logger.warning("Could not take the invitation of account #{id} back: #{Exception.message(error)}")
  end

  @doc "A new link for an invited user (the old one stops working)."
  @spec resend(Context.t(), String.t(), String.t()) :: :ok
  def resend(%Context{} = context, id, language) do
    account = invited!(id)
    email = account.email || AccountProblemError.raise!(409, :no_address)
    send_invitation(context, id, email, suggested_of(id), language)
  end

  @doc "Another address for an invited user; the link goes there, the old one stops working."
  @spec change_email(Context.t(), String.t(), String.t(), String.t()) :: :ok
  def change_email(%Context{} = context, id, email, language) do
    _account = invited!(id)
    address = address!(email)

    case Users.account_by_email(address) do
      %Account{id: other} when other != id -> AccountProblemError.raise!(409, :address_other_account, address: address)
      _ -> :ok
    end

    :ok = Users.set_email(id, address)
    send_invitation(context, id, address, suggested_of(id), language)
  end

  defp suggested_of(id) do
    case Invitations.of(id) do
      nil -> nil
      invitation -> invitation.suggested_name
    end
  end

  @doc """
  What the sign-up page shows of the link `token`. Why it doesn't work is its `code` (`:invitation_unknown`,
  `:invitation_used`, `:invitation_expired`, `:signed_up_already`); its words are the routes' to add.
  """
  @spec invitation(String.t(), DateTime.t()) :: InvitationInfo.t()
  def invitation(token, now \\ DateTime.utc_now()) do
    invitation = Invitations.find(Tokens.token_hash(token))

    problem =
      cond do
        invitation == nil -> :invitation_unknown
        invitation.used_at != nil -> :invitation_used
        DateTime.compare(invitation.expires_at, now) != :gt -> :invitation_expired
        signed_up?(invitation.user_id) -> :signed_up_already
        true -> nil
      end

    if problem do
      %InvitationInfo{valid: false, code: problem}
    else
      sessions = SessionDrafts.asked(invitation.user_id)

      %InvitationInfo{
        valid: true,
        email: invitation.email,
        suggested_name: invitation.suggested_name,
        sessions: sessions
      }
    end
  end

  @doc """
  Whoever the invitation `token` is for doesn't want it: the invited account goes, with its parts in sessions; the
  sessions being put together keep that they declined.
  """
  @spec decline(Context.t(), String.t()) :: :ok
  def decline(%Context{} = context, token) do
    info = invitation(token)
    if not info.valid, do: AccountProblemError.raise!(410, info.code)
    %{user_id: id} = Invitations.find(Tokens.token_hash(token)) || AccountProblemError.raise!(410, :link_doesnt_work)
    :ok = Drafts.decline_all(id)
    :ok = Users.delete(id)
    _ = context.renew_only_theirs.(id)
    _ = context.refresh_sessions.()
    Logger.info("Account #{id} declined its invitation: it is gone")
  end

  defp signed_up?(id) do
    case Users.account(id) do
      %Account{signed_up_at: %DateTime{}} -> true
      _ -> false
    end
  end

  @typedoc "A sign-up: `sessions`, the ones being put together they agreed to take part in (of `invitation/2`'s)."
  @type sign_up :: %{
          token: String.t(),
          name: String.t(),
          password: String.t(),
          auto_delete: String.t(),
          sessions: [String.t()]
        }

  @doc """
  Signs up with the invitation `token` as `name` with `password` and the deletion period `auto_delete` (a code of
  `AutoDelete`); the new login's token (for the cookie).
  """
  @spec sign_up(Context.t(), sign_up(), DateTime.t()) :: String.t()
  def sign_up(%Context{} = context, %{token: token, name: name, password: password} = asked, now \\ DateTime.utc_now()) do
    info = invitation(token, now)
    if not info.valid, do: AccountProblemError.raise!(410, info.code)
    name = String.trim(name)
    name_ok!(name)
    # Not an obvious one: the name being chosen, the invitation's address
    password_ok!(password, name, info.email)
    if Users.find_active_by_name(name), do: AccountProblemError.raise!(409, :name_taken, name: name)
    hash = Tokens.token_hash(token)
    invitation = Invitations.find(hash) || AccountProblemError.raise!(410, :link_doesnt_work)
    password_hash = PasswordHasher.hash(password)
    # The link is used with the sign-up or not at all: the unique index decides if two people take the same name at
    # once, and the one too late keeps their link for another name
    case Users.sign_up_invited(hash, invitation.user_id, name, password_hash, AutoDelete.of(asked.auto_delete), now) do
      :done -> :ok
      :link_used -> AccountProblemError.raise!(410, :invitation_used)
      :signed_up_already -> AccountProblemError.raise!(410, :signed_up_already)
      :name_taken -> AccountProblemError.raise!(409, :name_taken, name: name)
    end

    :ok = SessionDrafts.confirm(invitation.user_id, asked.sessions)
    _ = context.refresh_sessions.()
    Logger.info("Account #{invitation.user_id} signed up as #{name}")
    user = Users.find_active(invitation.user_id) || AccountProblemError.raise!(410, :account_gone)
    LoginService.start(user)
  end

  @doc "`user`'s own account, for the settings page."
  @spec view(Context.t(), User.t(), DateTime.t()) :: AccountView.t()
  def view(%Context{} = context, %User{} = user, now \\ DateTime.utc_now()) do
    activity = Users.activity_of(user.id)
    provider = AccountRules.provider_of(context.config, user)

    %AccountView{
      id: user.id,
      name: user.name,
      email: user.email,
      pending_email: EmailChanges.pending(user.id, now),
      auto_delete: AutoDelete.of(user.auto_delete),
      deletes_at: activity && Views.millis(AccountCleanup.deletes_at(activity, now)),
      administrator: user.administrator,
      two_factor: user.two_factor,
      recovery_codes_left: TwoFactor.codes_left(user),
      single_sign_on: provider && provider.name,
      # Only a web page: the app opens it in a new tab
      single_sign_on_account: provider && web_page(Oidc.account(provider)),
      language: Preferences.language(user.language),
      theme: Preferences.theme(user.theme),
      theme_mode: Preferences.theme_mode(user.theme_mode),
      font: if(Preferences.valid_font?(user.font), do: user.font),
      font_scope: Preferences.font_scope(user.font_scope),
      avatar: Avatars.hash_of(user.id),
      avatar_upload: avatar_upload(context, user.id)
    }
  end

  @doc "Whether `id` can upload an avatar: `on`, `off` (no moderator here), `blocked` (by an Administrator)."
  @spec avatar_upload(Context.t(), String.t()) :: String.t()
  def avatar_upload(%Context{moderator: nil}, _id), do: "off"
  def avatar_upload(_context, id), do: if(Avatars.block_of(id), do: "blocked", else: "on")

  defp web_page(url) do
    if String.starts_with?(url, "https://") or String.starts_with?(url, "http://"), do: url
  end

  @doc """
  `user`'s account as the provider has it (`wanted_name`, its `email`): at each login through it and when it says a
  person changed. The name made unique (another account may have it), the address only if no other account has it;
  an Administrator's two-factor login of before goes (the provider asks for the second factor). `email_verified`:
  whether the provider calls the address verified, kept for the Administrators to see (`nil`: it didn't say).
  """
  @spec sync_from_provider(Context.t(), User.t(), String.t(), String.t() | nil, boolean() | nil) :: :ok
  def sync_from_provider(%Context{} = context, %User{} = user, wanted_name, email, email_verified \\ nil) do
    provider = context.config.oidc && context.config.oidc.name
    if wanted_name != user.name, do: rename_from_provider(context, user, wanted_name, provider)
    address = valid_address(email)
    theirs = same_address?(address, user.email) or take_address(user, address, provider)
    # Only about the address the account has from the provider
    if theirs and email_verified != nil, do: Users.set_email_verified_by_provider(user.id, email_verified)
    end_own_two_factor(user, provider)
  end

  defp valid_address(nil), do: nil

  defp valid_address(email) do
    address = EmailAddresses.normalize(email)
    if EmailAddresses.valid?(address), do: address
  end

  defp end_own_two_factor(%User{two_factor: true, administrator: true} = user, provider) do
    :ok = TwoFactor.reset(user.id)
    Logger.info("#{user.name}'s two-factor login of before is off: #{provider} asks for the second factor")
  end

  defp end_own_two_factor(_user, _provider), do: :ok

  defp rename_from_provider(context, user, wanted_name, provider) do
    name =
      SingleSignOn.unique_name(wanted_name, fn taken ->
        case Users.find_active_by_name(taken) do
          %User{id: id} when id != user.id -> true
          _ -> false
        end
      end)

    if name != user.name do
      :ok = Users.rename(user.id, name)
      _ = context.refresh_sessions.()
      Logger.info("#{user.name} is called #{name} now (#{provider})")
    end
  end

  defp take_address(_user, nil, _provider), do: false

  defp take_address(user, address, provider) do
    if Users.account_by_email(address) == nil do
      :ok = Users.set_email(user.id, address)
      Logger.info("#{user.name} has a new address (#{provider})")
      true
    else
      false
    end
  end

  @doc "A new name: unique among active accounts; the running sessions show it, the finished ones keep the old one."
  @spec rename(Context.t(), User.t(), String.t()) :: :ok
  def rename(%Context{} = context, %User{} = user, name) do
    :ok = AccountRules.require_own!(context.config, user)
    clean = String.trim(name)
    name_ok!(clean)

    if clean != user.name do
      case Users.find_active_by_name(clean) do
        %User{id: id} when id != user.id -> AccountProblemError.raise!(409, :name_taken, name: clean)
        _ -> :ok
      end

      try do
        :ok = Users.rename(user.id, clean)
      rescue
        _error -> AccountProblemError.raise!(409, :name_taken, name: clean)
      end

      _ = context.refresh_sessions.()
      Logger.info("#{user.name} is called #{clean} now")
    end

    :ok
  end

  @doc """
  A new password after the current one; every login ends (the ones waiting for their code too), this one gets a new
  token (for the cookie).
  """
  @spec change_password(Context.t(), User.t(), String.t(), String.t()) :: String.t()
  def change_password(%Context{} = context, %User{} = user, current, password) do
    :ok = AccountRules.require_own!(context.config, user)
    if not PasswordHasher.verify(current, user.password_hash), do: AccountProblemError.raise!(403, :wrong_password)
    password_ok!(password, user.name, user.email)
    :ok = Users.set_password(user.id, PasswordHasher.hash(password))
    :ok = PendingLogins.forget(context.pending_logins, user.id)
    Logger.info("#{user.name} has a new password")
    LoginService.start(user)
  end

  @doc """
  A new e-mail address: a confirmation link goes there; until it's opened, the old address stays. Each try counts
  towards `user`'s mails, one refused for an address of another account too (nobody tries address after address).
  """
  @spec request_email(Context.t(), User.t(), String.t(), String.t()) :: :ok
  def request_email(%Context{} = context, %User{} = user, email, language) do
    :ok = AccountRules.require_own!(context.config, user)
    address = address!(email)
    if same_address?(address, user.email), do: AccountProblemError.raise!(400, :same_address)
    :ok = MailLimits.count(context.mail_limits, user.id)
    if Users.account_by_email(address), do: AccountProblemError.raise!(409, :address_other_account, address: address)
    token = Tokens.new_token()
    expires = DateTime.add(DateTime.utc_now(), @email_confirmation_valid_days * @day_ms, :millisecond)
    :ok = EmailChanges.create(Tokens.token_hash(token), user.id, address, expires)
    link = "#{context.config.public_url}/#/email/#{token}"
    mail = Mails.email_confirmation(address, user.name, link, @email_confirmation_valid_days, language)

    case context.mailer.(mail) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning("Could not send the address confirmation of #{user.name}: #{reason}")
        AccountProblemError.raise!(502, :mail_failed, address: address, reason: reason)
    end

    # The address so far is told (changing it asks for no password): whoever it wasn't can still act
    if user.email, do: tell_old_address(context, user, address, language)
    :ok
  end

  defp same_address?(nil, _own), do: false
  defp same_address?(_address, nil), do: false
  defp same_address?(address, own), do: String.downcase(address) == String.downcase(own)

  defp tell_old_address(context, user, address, language) do
    case context.mailer.(Mails.address_change(user.email, user.name, address, language)) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning("Could not tell #{user.name} at their address so far about the new one asked for: #{reason}")
    end
  end

  @doc "The link of a confirmation mail: its address becomes the account's; the address, for the answer."
  @spec confirm_email(String.t(), DateTime.t()) :: String.t()
  def confirm_email(token, now \\ DateTime.utc_now()) do
    change = EmailChanges.take(Tokens.token_hash(token), now) || AccountProblemError.raise!(410, :confirmation_gone)

    case Users.account_by_email(change.email) do
      %Account{id: other} when other != change.user_id ->
        AccountProblemError.raise!(409, :address_other_account_now, address: change.email)

      _ ->
        :ok
    end

    if Users.account(change.user_id) == nil, do: AccountProblemError.raise!(410, :account_gone)
    :ok = Users.set_email(change.user_id, change.email)
    Logger.info("Account #{change.user_id} confirmed its new address")
    change.email
  end

  @doc "The language `user` reads the app in (and gets their mails in); `nil`: their browser's."
  @spec set_language(User.t(), String.t() | nil) :: :ok
  def set_language(%User{} = user, language), do: Users.set_language(user.id, Preferences.language(language))

  @doc "The theme and mode `user` sees the app in (codes; `nil`: the default theme, automatic)."
  @spec set_theme(User.t(), String.t() | nil, String.t() | nil) :: :ok
  def set_theme(%User{} = user, theme, mode) do
    Users.set_theme(user.id, Preferences.theme(theme), Preferences.theme_mode(mode))
  end

  @doc """
  The time zone `user`'s mails give their times in: an IANA name (`Europe/Berlin`, the browser's), at most 64
  characters, one known here (`TimeZones`); refused (400, `no_such_time_zone`) otherwise.
  """
  @spec set_time_zone(User.t(), String.t()) :: :ok
  def set_time_zone(%User{} = user, zone) do
    name = String.trim(zone)
    known = Text.units(name) in 1..TimeZones.max_length() and TimeZones.known?(name)
    if not known, do: AccountProblemError.raise!(400, :no_such_time_zone)
    Users.set_time_zone(user.id, name)
  end

  @doc "The font `user` reads the app in (`nil`: the theme's), and where it shows (`auto`, `all`, `headings`)."
  @spec set_font(User.t(), String.t() | nil, String.t()) :: :ok
  def set_font(%User{} = user, font, scope) do
    if not Preferences.valid_font?(font), do: AccountProblemError.raise!(400, :no_such_font)
    scope = Preferences.font_scope(scope)
    Users.set_font(user.id, font, if(scope == "auto", do: nil, else: scope))
  end

  @doc "When the account deletes itself (a code of `AutoDelete`); not an account the provider deletes."
  @spec set_auto_delete(Context.t(), User.t(), String.t()) :: :ok
  def set_auto_delete(%Context{} = context, %User{} = user, auto_delete) do
    case AccountRules.provider_of(context.config, user) do
      nil -> Users.set_auto_delete(user.id, AutoDelete.of(auto_delete))
      provider -> AccountProblemError.raise!(409, :deleted_with_sso, provider: provider.name)
    end
  end

  @doc "Every account for the admin panel, invited ones too: the active ones first, by name (or address)."
  @spec list(Context.t(), DateTime.t()) :: [AdminUser.t()]
  def list(%Context{} = context, now \\ DateTime.utc_now()) do
    due = Map.new(Users.activity(), &{&1.user.id, AccountCleanup.deletes_at(&1, now)})
    expires = Map.new(Invitations.all(), fn {id, invitation} -> {id, invitation.expires_at} end)
    created = context.running_created.()
    members = context.sessions_of.()
    avatars = {Avatars.hashes(), Avatars.blocks()}

    Users.accounts()
    |> Enum.map(&row(context, &1, members, due[&1.id], expires[&1.id], created, avatars, now))
    |> Enum.sort_by(&{&1.state != "active", String.downcase(&1.name || &1.email || "")})
  end

  @doc "The account `id` as `list/2` has it (an invitation just made); `AccountProblemError` (404) if there is none."
  @spec listed(Context.t(), String.t(), DateTime.t()) :: AdminUser.t()
  def listed(%Context{} = context, id, now \\ DateTime.utc_now()) do
    account = Users.account(id) || AccountProblemError.raise!(404, :no_account)
    activity = Users.activity_of(id)
    due = activity && AccountCleanup.deletes_at(activity, now)
    invitation = Invitations.of(id)
    expires = invitation && invitation.expires_at
    created = %{id => context.running_created_by.(id)}
    avatars = {%{id => Avatars.hash_of(id)}, %{id => Avatars.block_of(id)}}
    row(context, account, context.sessions_of.(), due, expires, created, avatars, now)
  end

  # An account's row in the list: with the sessions it is in, when it is deleted and its invitation expires, and how
  # many running sessions of its own it has; `avatars`: the hashes and the blocks, by account
  defp row(context, %Account{} = account, members, deletes_at, invitation_expires, created, {hashes, blocks}, now) do
    invited = account.signed_up_at == nil
    kept_from = blocks[account.id]

    %AdminUser{
      id: account.id,
      name: account.name,
      email: account.email,
      state: if(invited, do: "invited", else: "active"),
      administrator: account.administrator,
      sessions: members |> Map.get(account.id, []) |> Enum.sort(),
      created_at: Views.millis(account.created_at),
      invitation_expires_at: if(invited, do: Views.millis(invitation_expires)),
      auto_delete: AutoDelete.of(account.auto_delete),
      deletes_at: Views.millis(deletes_at),
      password: account.has_password,
      single_sign_on: account.linked,
      provider: if(account.linked and context.config.oidc != nil, do: context.config.oidc.name),
      email_verified: if(account.linked and account.email != nil, do: account.email_verified_by_provider),
      two_factor: account.two_factor,
      language: account.language,
      block: block_view(account.block, now),
      session_limit: account.session_limit,
      sessions_running: Map.get(created, account.id, 0),
      avatar: hashes[account.id],
      avatar_block: kept_from && %{since: Views.millis(kept_from.at), by: kept_from.by}
    }
  end

  defp block_view(nil, _now), do: nil

  defp block_view(block, now) do
    if Block.holds?(block, now) do
      %AccountBlock{since: Views.millis(block.at), until: Views.millis(block.until), reason: block.reason, by: block.by}
    end
  end

  @doc """
  Keeps the account `id` out, by the Administrator `by`: timed out for `time_out` (a code: `1h` … `30d`), or
  suspended until it is taken back (`nil`), with a `reason` they are told (optional). Its logins end at once (and the
  slots only it plays get new passwords), the next try to log in is told why, and a mail tells them too. Never an
  Administrator's account, so never one's own; not an invitation.
  """
  @spec keep_out(Context.t(), String.t(), String.t() | nil, String.t() | nil, User.t(), DateTime.t()) :: :ok
  def keep_out(%Context{} = context, id, time_out, reason, %User{} = by, now \\ DateTime.utc_now()) do
    account = theirs!(id, by)
    if account.signed_up_at == nil, do: AccountProblemError.raise!(409, :not_signed_up_yet, name: account.email || id)
    reason = AccountRules.reason!(reason)
    hours = time_out && (time_out_hours(time_out) || AccountProblemError.raise!(400, :not_possible))
    until = hours && DateTime.add(now, hours * 3600, :second)
    :ok = Users.block(id, until, reason, by.name, now)
    # Its game clients can't connect with the passwords of the slots only it plays any more
    _ = context.renew_only_theirs.(id)
    _ = context.refresh_sessions.()
    how = if until, do: "timed out (until #{DateTime.to_iso8601(until)})", else: "suspended"
    Logger.info("#{by.name} #{how} #{account.name}#{if reason, do: ": #{reason}", else: ""}")
    shown = until && LoginService.time_for(until, account.time_zone)
    tell(context, account, &Mails.kept_out(&1, &2, shown, reason, &3))
  end

  @doc "Lets the account `id` in again before its time (or after a suspension), by the Administrator `by`."
  @spec let_in(Context.t(), String.t(), User.t(), DateTime.t()) :: :ok
  def let_in(%Context{} = context, id, %User{} = by, now \\ DateTime.utc_now()) do
    account = theirs!(id, by)
    kept_out = account.block != nil and Block.holds?(account.block, now)
    if not kept_out, do: AccountProblemError.raise!(409, :not_kept_out, name: account.name || id)
    :ok = Users.unblock(id)
    _ = context.refresh_sessions.()
    Logger.info("#{by.name} let #{account.name} in again")
    tell(context, account, &Mails.let_in(&1, &2, &3))
  end

  @doc """
  Deletes the account `id`, by the Administrator `by`, with a `reason` they are told (optional): as it deletes itself
  (the sessions keep its name; the slots only it plays get new passwords), told by mail before its address goes. An
  invitation is taken back without a mail.
  """
  @spec remove(Context.t(), String.t(), String.t() | nil, User.t()) :: :ok
  def remove(%Context{} = context, id, reason, %User{} = by) do
    account = theirs!(id, by)
    reason = AccountRules.reason!(reason)
    if account.signed_up_at != nil, do: tell(context, account, &Mails.removed(&1, &2, reason, &3))
    :ok = Users.delete(id)
    _ = context.renew_only_theirs.(id)
    _ = context.refresh_sessions.()
    Logger.info("#{by.name} deleted the account of #{account.name || id}#{if reason, do: ": #{reason}", else: ""}")
  end

  @doc """
  The account `id`'s own limit of running sessions (`limit`: 0 to 20; `nil`: the default again), by the Administrator
  `by`. An Administrator's account has no limit, so none is set for one.
  """
  @spec set_session_limit(String.t(), integer() | nil, User.t()) :: :ok
  def set_session_limit(id, limit, %User{} = by) do
    account = Users.account(id) || AccountProblemError.raise!(404, :no_account)
    if account.administrator, do: AccountProblemError.raise!(409, :administrator_elsewhere, name: account.name || id)

    if limit != nil and limit not in 0..@max_sessions_per_user,
      do: AccountProblemError.raise!(400, :sessions_per_user, max: @max_sessions_per_user)

    :ok = Users.set_session_limit(id, limit)
    Logger.info("#{by.name} set the sessions of #{account.name || id} to #{limit || "the default"}")
  end

  @doc "The account `id` for an action of the Administrator `by` on it: not their own, not an Administrator's."
  @spec theirs!(String.t(), User.t()) :: Account.t()
  def theirs!(id, %User{} = by) do
    account = Users.account(id) || AccountProblemError.raise!(404, :no_account)
    if id == by.id, do: AccountProblemError.raise!(409, :not_your_own)

    case account do
      %Account{administrator: false} -> account
      _administrator -> AccountProblemError.raise!(409, :administrator_elsewhere, name: account.name || id)
    end
  end

  # A mail to `account` in its language, if it has an address; one that can't be sent is only logged
  defp tell(_context, %Account{email: nil}, _mail), do: :ok

  defp tell(context, %Account{} = account, mail) do
    language = Preferences.language_or(account.language, Preferences.default_language())

    case context.mailer.(mail.(account.email, account.name || "", language)) do
      :ok -> :ok
      {:error, reason} -> Logger.warning("Could not send a mail to #{account.name}: #{reason}")
    end
  end

  defp invited!(id) do
    account = Users.account(id) || AccountProblemError.raise!(404, :no_account)
    if account.signed_up_at != nil, do: AccountProblemError.raise!(409, :signed_up, name: account.name)
    account
  end

  defp address!(email) do
    address = EmailAddresses.normalize(email)
    if not EmailAddresses.valid?(address), do: AccountProblemError.raise!(400, :not_an_address, address: email)
    address
  end

  defp name_ok!(name) do
    case AccountRules.name_problem(name) do
      nil -> :ok
      refusal -> AccountProblemError.raise!(400, refusal)
    end
  end

  defp password_ok!(password, name, email) do
    case PasswordRules.problem(password, name, email) do
      nil -> :ok
      refusal -> AccountProblemError.raise!(400, refusal)
    end
  end

  # The invitation mail, in the language of who invites (they know whom they invite)
  defp send_invitation(context, id, email, suggested_name, language) do
    token = Tokens.new_token()
    expires = DateTime.add(DateTime.utc_now(), @invitation_valid_days * @day_ms, :millisecond)
    :ok = Invitations.create(Tokens.token_hash(token), id, email, suggested_name, expires)
    link = "#{context.config.public_url}/#/invite/#{token}"
    mail = Mails.invitation(email, link, @invitation_valid_days, language, "account #{id}")

    case context.mailer.(mail) do
      :ok ->
        :ok

      {:error, reason} ->
        Logger.warning("Could not send the invitation of account #{id}: #{reason}")
        AccountProblemError.raise!(502, :invitation_failed, address: email, reason: reason)
    end
  end
end
