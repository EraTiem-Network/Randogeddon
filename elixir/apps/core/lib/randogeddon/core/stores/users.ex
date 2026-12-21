defmodule Randogeddon.Core.Stores.Users do
  @moduledoc """
  The accounts (AccountStores.kt's `UserStore`). Names and e-mail addresses are compared without regard to case, like
  the unique indexes in the schema. Deleting keeps the row (its ID stays in the sessions) and clears the rest. IDs are
  text, times `DateTime` in UTC.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Stores.AccountRows

  defmodule Block do
    @moduledoc """
    An account an Administrator keeps out: since `at`, `until` when (`nil`: suspended, until it is taken back), the
    `reason` the person is told and `by` whom (AccountStores.kt's `Block`).
    """

    @enforce_keys [:at, :until, :reason, :by]
    defstruct [:at, :until, :reason, :by]

    @type t :: %__MODULE__{
            at: DateTime.t(),
            until: DateTime.t() | nil,
            reason: String.t() | nil,
            by: String.t() | nil
          }

    @doc "Whether it still holds at `now`: a time-out that ran out doesn't."
    @spec holds?(t(), DateTime.t()) :: boolean()
    def holds?(%__MODULE__{until: nil}, _now), do: true
    def holds?(%__MODULE__{until: until}, now), do: DateTime.compare(now, until) == :lt
  end

  defmodule User do
    @moduledoc """
    A user who signed up: they have a name and a password (AccountStores.kt's `User`). `login_method`: how the current
    login was made (`password`, `oidc`, `link`, `bridge`; `nil` outside a login); `language`, `theme`, `theme_mode`,
    `font`, `font_scope` their choices by code (`nil`: the default); `block` an Administrator keeping them out (it may
    have run out); `session_limit` their own limit (`nil`: the default); `time_zone` an IANA name (`nil`: UTC).
    """

    alias Randogeddon.Core.Stores.Users.Block

    @enforce_keys [:id, :name, :password_hash]
    defstruct [
      :id,
      :name,
      :password_hash,
      administrator: false,
      email: nil,
      auto_delete: "never",
      two_factor: false,
      login_method: nil,
      language: nil,
      theme: nil,
      theme_mode: nil,
      font: nil,
      font_scope: nil,
      block: nil,
      session_limit: nil,
      time_zone: nil
    ]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t(),
            password_hash: String.t(),
            administrator: boolean(),
            email: String.t() | nil,
            auto_delete: String.t(),
            two_factor: boolean(),
            login_method: String.t() | nil,
            language: String.t() | nil,
            theme: String.t() | nil,
            theme_mode: String.t() | nil,
            font: String.t() | nil,
            font_scope: String.t() | nil,
            block: Block.t() | nil,
            session_limit: integer() | nil,
            time_zone: String.t() | nil
          }

    @doc "They can't log in at `now`: timed out or suspended."
    @spec kept_out?(t(), DateTime.t()) :: boolean()
    def kept_out?(%__MODULE__{block: nil}, _now), do: false
    def kept_out?(%__MODULE__{block: block}, now), do: Block.holds?(block, now)
  end

  defmodule Account do
    @moduledoc """
    An account as the admin panel lists it, invited ones (no name, no password yet) too (AccountStores.kt's
    `Account`): `signed_up_at` `nil` while invited; how they log in (`has_password`, `linked` to the provider,
    `two_factor`); whether the provider calls their address verified (`nil`: not its address, or it didn't say).
    """

    alias Randogeddon.Core.Stores.Users.Block

    @enforce_keys [:id, :name, :email, :administrator, :created_at, :signed_up_at, :auto_delete]
    defstruct [
      :id,
      :name,
      :email,
      :administrator,
      :created_at,
      :signed_up_at,
      :auto_delete,
      language: nil,
      has_password: false,
      linked: false,
      two_factor: false,
      block: nil,
      session_limit: nil,
      email_verified_by_provider: nil,
      time_zone: nil
    ]

    @type t :: %__MODULE__{
            id: String.t(),
            name: String.t() | nil,
            email: String.t() | nil,
            administrator: boolean(),
            created_at: DateTime.t(),
            signed_up_at: DateTime.t() | nil,
            auto_delete: String.t(),
            language: String.t() | nil,
            has_password: boolean(),
            linked: boolean(),
            two_factor: boolean(),
            block: Block.t() | nil,
            session_limit: integer() | nil,
            email_verified_by_provider: boolean() | nil,
            time_zone: String.t() | nil
          }
  end

  defmodule AccountActivity do
    @moduledoc """
    What the automatic deletion of `user`'s account goes by (AccountStores.kt's `AccountActivity`): the end of their
    last finished session (`nil`: none finished), whether they play in a session that isn't finished (no deletion while
    it runs), and when they were warned.
    """

    alias Randogeddon.Core.Stores.Users.Account

    @enforce_keys [:user, :last_session_end, :playing, :warned_at]
    defstruct [:user, :last_session_end, :playing, :warned_at]

    @type t :: %__MODULE__{
            user: Account.t(),
            last_session_end: DateTime.t() | nil,
            playing: boolean(),
            warned_at: DateTime.t() | nil
          }
  end

  @type sign_up :: :done | :link_used | :signed_up_already | :name_taken

  # Every column a user or an account is read from, in this order (`fields`)
  @fields [
    :id,
    :name,
    :password_hash,
    :is_admin,
    :email,
    :auto_delete,
    :totp_enabled_at,
    :language,
    :theme,
    :theme_mode,
    :font,
    :font_scope,
    :blocked_at,
    :blocked_until,
    :blocked_reason,
    :blocked_by,
    :session_limit,
    :time_zone,
    :created_at,
    :signed_up_at,
    :oidc_subject,
    :email_verified_by_provider,
    :delete_warned_at
  ]
  @select "SELECT #{Enum.map_join(@fields, ", ", &Atom.to_string/1)} FROM users"
  @signed_up "deleted_at IS NULL AND signed_up_at IS NOT NULL"
  @create "INSERT INTO users (id, name, password_hash, email, created_at, signed_up_at) " <>
            "VALUES ($1, $2, $3, $4, $5, $5)"
  @block "UPDATE users SET blocked_at = $2, blocked_until = $3, blocked_reason = $4, blocked_by = $5 WHERE id = $1"
  # What a deleted account keeps: its ID, when it was made, when it was deleted
  @cleared "UPDATE users SET name = NULL, language = NULL, theme = NULL, theme_mode = NULL, font = NULL, " <>
             "font_scope = NULL, session_limit = NULL, email_verified_by_provider = NULL, time_zone = NULL, " <>
             "password_hash = NULL, email = NULL, is_admin = false, auto_delete = 'never', " <>
             "delete_warned_at = NULL, totp_secret = NULL, totp_enabled_at = NULL, totp_last_step = NULL, " <>
             "oidc_subject = NULL, blocked_at = NULL, blocked_until = NULL, blocked_reason = NULL, " <>
             "blocked_by = NULL, deleted_at = $2 WHERE id = $1"
  @named "SELECT EXISTS (SELECT 1 FROM session_worlds WHERE user_id = $1) OR " <>
           "EXISTS (SELECT 1 FROM session_roles WHERE user_id = $1) OR " <>
           "EXISTS (SELECT 1 FROM sessions WHERE created_by = $1)"
  @played "SELECT w.user_id, s.finished_at FROM session_worlds w JOIN sessions s ON s.id = w.session_id " <>
            "WHERE w.user_id = ANY($1) UNION ALL " <>
            "SELECT r.user_id, s.finished_at FROM session_roles r JOIN sessions s ON s.id = r.session_id " <>
            "WHERE r.user_id = ANY($1)"
  @sign_up "UPDATE users SET name = $2, password_hash = $3, auto_delete = $4, signed_up_at = $5 " <>
             "WHERE id = $1 AND signed_up_at IS NULL AND deleted_at IS NULL"
  # What else goes with a deleted account
  @account_rows ~w(login_sessions recovery_codes invitations email_changes login_links password_resets)

  @doc "The users who signed up and aren't deleted."
  @spec active() :: [User.t()]
  def active, do: Database.transaction(fn -> users("#{@select} WHERE #{@signed_up}", []) end)

  @doc "The active user named `name` (in any case); `nil`: none."
  @spec find_active_by_name(String.t()) :: User.t() | nil
  def find_active_by_name(name) do
    Database.transaction(fn ->
      one_user("#{@select} WHERE lower(name) = $1 AND #{@signed_up}", [String.downcase(name)])
    end)
  end

  @doc "The user who logs in as `name_or_email`: an address if it has an `@` (names can't), a name otherwise."
  @spec find_login(String.t()) :: User.t() | nil
  def find_login(name_or_email) do
    column = if String.contains?(name_or_email, "@"), do: "email", else: "name"

    Database.transaction(fn ->
      one_user("#{@select} WHERE lower(#{column}) = $1 AND #{@signed_up}", [String.downcase(name_or_email)])
    end)
  end

  @doc "The active user `id`; `nil`: none (not signed up, deleted)."
  @spec find_active(String.t()) :: User.t() | nil
  def find_active(id) do
    Database.transaction(fn -> one_user("#{@select} WHERE id = $1 AND #{@signed_up}", [AccountRows.raw(id)]) end)
  end

  @doc "The account linked to the provider's user `subject` (the ID token's `sub`)."
  @spec find_by_subject(String.t()) :: User.t() | nil
  def find_by_subject(subject) do
    Database.transaction(fn -> one_user("#{@select} WHERE oidc_subject = $1 AND #{@signed_up}", [subject]) end)
  end

  @doc """
  Links `id` to the provider's user `subject`; `false` if another account has it (the column's unique index decides,
  also for two at once), or `id` is linked to another.
  """
  @spec link_subject(String.t(), String.t()) :: boolean()
  def link_subject(id, subject) do
    statement = "UPDATE users SET oidc_subject = $2 WHERE id = $1 AND (oidc_subject IS NULL OR oidc_subject = $2)"
    Database.transaction(fn -> AccountRows.count(statement, [AccountRows.raw(id), subject]) == 1 end)
  rescue
    error in DatabaseError -> if AccountRows.unique_violation?(error), do: false, else: reraise(error, __STACKTRACE__)
  end

  @doc "A signed-up user right away (the host's commands, tests, single sign-on); the others are invited."
  @spec create(String.t(), String.t(), DateTime.t(), String.t() | nil) :: User.t()
  def create(name, password_hash, now \\ DateTime.utc_now(), email \\ nil) do
    id = AccountRows.new_id()
    at = AccountRows.stored(now)

    Database.transaction(fn ->
      _ = Database.rows(@create, [AccountRows.raw(id), name, password_hash, email, at])
      %User{id: id, name: name, password_hash: password_hash, email: email}
    end)
  end

  @doc "Administrators reach the admin panel."
  @spec set_admin(String.t(), boolean()) :: :ok
  def set_admin(id, admin), do: update(id, "is_admin = $2", [admin])

  @doc "Sets a new password and ends every login of the user."
  @spec set_password(String.t(), String.t()) :: :ok
  def set_password(id, password_hash) do
    Database.transaction(fn ->
      _ = Database.rows("UPDATE users SET password_hash = $2 WHERE id = $1", [AccountRows.raw(id), password_hash])
      _ = Database.rows("DELETE FROM login_sessions WHERE user_id = $1", [AccountRows.raw(id)])
      :ok
    end)
  end

  @doc "Every account that isn't deleted, invited ones too."
  @spec accounts() :: [Account.t()]
  def accounts do
    Database.transaction(fn ->
      "#{@select} WHERE deleted_at IS NULL" |> Database.rows() |> Enum.map(&(&1 |> fields() |> to_account()))
    end)
  end

  @doc "The account `id` (signed up or invited); `nil`: none, or deleted."
  @spec account(String.t()) :: Account.t() | nil
  def account(id) do
    Database.transaction(fn ->
      one_account("#{@select} WHERE id = $1 AND deleted_at IS NULL", [AccountRows.raw(id)])
    end)
  end

  @doc "The active account with `email` (signed up or invited)."
  @spec account_by_email(String.t()) :: Account.t() | nil
  def account_by_email(email) do
    Database.transaction(fn ->
      one_account("#{@select} WHERE lower(email) = $1 AND deleted_at IS NULL", [String.downcase(email)])
    end)
  end

  @doc "A new account for `email`, without a name and password until its user signs up."
  @spec invite(String.t(), DateTime.t()) :: Account.t()
  def invite(email, now \\ DateTime.utc_now()) do
    id = AccountRows.new_id()

    Database.transaction(fn ->
      statement = "INSERT INTO users (id, email, created_at) VALUES ($1, $2, $3)"
      _ = Database.rows(statement, [AccountRows.raw(id), email, AccountRows.stored(now)])

      %Account{
        id: id,
        name: nil,
        email: email,
        administrator: false,
        created_at: now,
        signed_up_at: nil,
        auto_delete: "never"
      }
    end)
  end

  @doc """
  The invited user `id` chose their name and password; `false` if they had signed up already (or were deleted). Their
  name goes into the sessions they were put in meanwhile.
  """
  @spec sign_up(String.t(), String.t(), String.t(), String.t(), DateTime.t()) :: boolean()
  def sign_up(id, name, password_hash, auto_delete, now \\ DateTime.utc_now()) do
    Database.transaction(fn -> sign_up_in(id, name, password_hash, auto_delete, now) end)
  end

  @doc """
  The invited user `id` signs up with the invitation link `invitation` (its token's hash): the link is used and the
  account gets its name and password (`sign_up/5`) in one transaction, so a sign-up that doesn't happen leaves the
  link as it was. `:name_taken`: another account took `name` a moment before (the unique index decided).
  """
  @spec sign_up_invited(String.t(), String.t(), String.t(), String.t(), String.t(), DateTime.t()) :: sign_up()
  def sign_up_invited(invitation, id, name, password_hash, auto_delete, now \\ DateTime.utc_now()) do
    use = "UPDATE invitations SET used_at = $2 WHERE token_hash = $1 AND used_at IS NULL"

    Database.transaction(fn ->
      used = AccountRows.count(use, [invitation, AccountRows.stored(now)]) > 0

      cond do
        not used -> :link_used
        # The link stays used: it is no good for an account that has signed up
        sign_up_in(id, name, password_hash, auto_delete, now) -> :done
        true -> :signed_up_already
      end
    end)
  rescue
    # Only the name's unique index (the transaction was rolled back, the link with it); anything else goes on
    error in DatabaseError ->
      if AccountRows.unique_violation?(error), do: :name_taken, else: reraise(error, __STACKTRACE__)
  end

  @doc "A new name: it shows in the sessions that aren't finished; finished ones keep the old one."
  @spec rename(String.t(), String.t()) :: :ok
  def rename(id, name) do
    Database.transaction(fn ->
      _ = Database.rows("UPDATE users SET name = $2 WHERE id = $1", [AccountRows.raw(id), name])
      name_in_running_sessions(id, name)
    end)
  end

  @doc """
  A new address (`nil`: none). What the provider said was about the address before, and a reset link that went to it
  doesn't set the password of an account that isn't at it any more.
  """
  @spec set_email(String.t(), String.t() | nil) :: :ok
  def set_email(id, email) do
    Database.transaction(fn ->
      statement = "UPDATE users SET email = $2, email_verified_by_provider = NULL WHERE id = $1"
      _ = Database.rows(statement, [AccountRows.raw(id), email])
      _ = Database.rows("DELETE FROM password_resets WHERE user_id = $1", [AccountRows.raw(id)])
      :ok
    end)
  end

  @doc "Whether the single sign-on provider calls `id`'s address verified; `nil`: it didn't say."
  @spec set_email_verified_by_provider(String.t(), boolean() | nil) :: :ok
  def set_email_verified_by_provider(id, verified), do: update(id, "email_verified_by_provider = $2", [verified])

  @doc "The language's code `id` reads the app in; `nil`: their browser's."
  @spec set_language(String.t(), String.t() | nil) :: :ok
  def set_language(id, language), do: update(id, "language = $2", [language])

  @doc "The theme and mode `id` sees the app in (codes); `nil`: the default theme, automatic."
  @spec set_theme(String.t(), String.t() | nil, String.t() | nil) :: :ok
  def set_theme(id, theme, mode), do: update(id, "theme = $2, theme_mode = $3", [theme, mode])

  @doc "The font `id` reads the app in (`original`, a theme's code; `nil`: the theme's), and where it shows."
  @spec set_font(String.t(), String.t() | nil, String.t() | nil) :: :ok
  def set_font(id, font, scope), do: update(id, "font = $2, font_scope = $3", [font, scope])

  @doc "The time zone `id`'s mails give their times in (an IANA name, checked by the caller); `nil`: not known, UTC."
  @spec set_time_zone(String.t(), String.t() | nil) :: :ok
  def set_time_zone(id, zone), do: update(id, "time_zone = $2", [zone])

  @doc "A new deletion period; a warning sent for the old one doesn't count any more."
  @spec set_auto_delete(String.t(), String.t()) :: :ok
  def set_auto_delete(id, auto_delete), do: update(id, "auto_delete = $2, delete_warned_at = NULL", [auto_delete])

  @doc "When `id` was warned of the deletion (`nil`: not, or no longer)."
  @spec mark_warned(String.t(), DateTime.t() | nil) :: :ok
  def mark_warned(id, at), do: update(id, "delete_warned_at = $2", [AccountRows.stored(at)])

  @doc """
  Deletes the account: its name, password, e-mail address, settings and link to the provider go, its logins,
  invitations, pending addresses, login links and password reset links too. The row stays (marked deleted) while a
  session names it (as a player, in a role, as its creator), so the sessions keep its ID, with the name it had in each
  of them; one no session ever named goes for good. The name is free again.
  """
  @spec delete(String.t(), DateTime.t()) :: :ok
  def delete(id, now \\ DateTime.utc_now()) do
    raw = AccountRows.raw(id)

    Database.transaction(fn ->
      _ = Database.rows(@cleared, [raw, AccountRows.stored(now)])
      Enum.each(@account_rows, fn table -> _ = Database.rows("DELETE FROM #{table} WHERE user_id = $1", [raw]) end)
      _ = if Database.rows(@named, [raw]) == [[false]], do: Database.rows("DELETE FROM users WHERE id = $1", [raw])
      :ok
    end)
  end

  @doc """
  Keeps `id` out from `now` `until` (`nil`: suspended, until taken back), with the `reason` they are told, noted as
  done `by`. Their logins end (bridge keys are logins too).
  """
  @spec block(String.t(), DateTime.t() | nil, String.t() | nil, String.t(), DateTime.t()) :: :ok
  def block(id, until, reason, by, now \\ DateTime.utc_now()) do
    raw = AccountRows.raw(id)

    Database.transaction(fn ->
      _ = Database.rows(@block, [raw, AccountRows.stored(now), AccountRows.stored(until), reason, by])
      _ = Database.rows("DELETE FROM login_sessions WHERE user_id = $1", [raw])
      :ok
    end)
  end

  @doc "How many running sessions of their own `id` may have at once; `nil`: the default."
  @spec set_session_limit(String.t(), integer() | nil) :: :ok
  def set_session_limit(id, limit), do: update(id, "session_limit = $2", [limit])

  @doc "Lets `id` in again."
  @spec unblock(String.t()) :: :ok
  def unblock(id) do
    update(id, "blocked_at = NULL, blocked_until = NULL, blocked_reason = NULL, blocked_by = NULL", [])
  end

  @doc "The signed-up accounts with an auto-deletion period, and what it counts from."
  @spec activity() :: [AccountActivity.t()]
  def activity, do: Database.transaction(fn -> activity_of_users(nil) end)

  @doc "`id`'s activity; `nil` if it isn't signed up or has no auto-deletion period."
  @spec activity_of(String.t()) :: AccountActivity.t() | nil
  def activity_of(id) do
    Database.transaction(fn ->
      case activity_of_users(id) do
        [activity] -> activity
        _ -> nil
      end
    end)
  end

  # The activity of every account, or only of `id`
  defp activity_of_users(id) do
    periods = "#{@select} WHERE #{@signed_up} AND auto_delete <> 'never'"
    rows = if id == nil, do: Database.rows(periods), else: Database.rows(periods <> " AND id = $1", [raw_id(id)])

    case Enum.map(rows, &fields/1) do
      [] -> []
      users -> with_played(users)
    end
  end

  defp raw_id(id), do: AccountRows.raw(id)

  defp with_played(users) do
    played = Database.rows(@played, [Enum.map(users, & &1.raw_id)])
    by_user = Enum.group_by(played, fn [user, _end] -> user end, fn [_user, ended] -> AccountRows.time(ended) end)

    Enum.map(users, fn row ->
      ends = Map.get(by_user, row.raw_id, [])
      finished = Enum.reject(ends, &is_nil/1)

      %AccountActivity{
        user: to_account(row),
        last_session_end: if(finished == [], do: nil, else: Enum.max(finished, DateTime)),
        playing: Enum.any?(ends, &is_nil/1),
        warned_at: row.delete_warned_at
      }
    end)
  end

  defp sign_up_in(id, name, password_hash, auto_delete, now) do
    values = [AccountRows.raw(id), name, password_hash, auto_delete, AccountRows.stored(now)]
    updated = AccountRows.count(@sign_up, values)

    _ = if updated > 0, do: name_in_running_sessions(id, name)
    updated > 0
  end

  defp name_in_running_sessions(id, name) do
    raw = AccountRows.raw(id)
    running = "session_id IN (SELECT id FROM sessions WHERE finished_at IS NULL)"
    _ = Database.rows("UPDATE session_worlds SET user_name = $2 WHERE user_id = $1 AND #{running}", [raw, name])
    _ = Database.rows("UPDATE session_roles SET user_name = $2 WHERE user_id = $1 AND #{running}", [raw, name])
    :ok
  end

  # `set` on `id`'s row, in a transaction of its own (`$1` is the ID, the values from `$2` on)
  defp update(id, set, values) do
    Database.transaction(fn ->
      _ = Database.rows("UPDATE users SET #{set} WHERE id = $1", [AccountRows.raw(id) | values])
      :ok
    end)
  end

  defp users(statement, params) do
    statement |> Database.rows(params) |> Enum.map(&(&1 |> fields() |> user())) |> Enum.reject(&is_nil/1)
  end

  defp one_user(statement, params) do
    case users(statement, params) do
      [user] -> user
      _ -> nil
    end
  end

  defp one_account(statement, params) do
    case Database.rows(statement, params) do
      [row] -> row |> fields() |> to_account()
      _ -> nil
    end
  end

  # A row by its columns' names, the ID as text (and as it came, `raw_id`), the times as DateTime
  defp fields(row) do
    @fields
    |> Enum.zip(row)
    |> Map.new(fn
      {field, %NaiveDateTime{} = at} -> {field, AccountRows.time(at)}
      {field, value} -> {field, value}
    end)
    |> then(fn fields -> Map.merge(fields, %{id: AccountRows.id(fields.id), raw_id: fields.id}) end)
  end

  # A user who signed up: without a name or a password (invited, deleted) none
  defp user(%{name: nil}), do: nil
  defp user(%{password_hash: nil}), do: nil

  defp user(row) do
    %User{
      id: row.id,
      name: row.name,
      password_hash: row.password_hash,
      administrator: row.is_admin,
      email: row.email,
      auto_delete: row.auto_delete,
      two_factor: row.totp_enabled_at != nil,
      language: row.language,
      theme: row.theme,
      theme_mode: row.theme_mode,
      font: row.font,
      font_scope: row.font_scope,
      block: block(row),
      session_limit: row.session_limit,
      time_zone: row.time_zone
    }
  end

  defp to_account(row) do
    %Account{
      id: row.id,
      name: row.name,
      email: row.email,
      administrator: row.is_admin,
      created_at: row.created_at,
      signed_up_at: row.signed_up_at,
      auto_delete: row.auto_delete,
      language: row.language,
      has_password: row.password_hash != nil,
      linked: row.oidc_subject != nil,
      two_factor: row.totp_enabled_at != nil,
      block: block(row),
      session_limit: row.session_limit,
      email_verified_by_provider: row.email_verified_by_provider,
      time_zone: row.time_zone
    }
  end

  defp block(%{blocked_at: nil}), do: nil

  defp block(row) do
    %Block{at: row.blocked_at, until: row.blocked_until, reason: row.blocked_reason, by: row.blocked_by}
  end
end
