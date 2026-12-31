defmodule Randogeddon.Tracker.Accounts.Context do
  @moduledoc """
  What the accounts' services work with: the settings, the box of the TOTP secrets (`SecretBox`), how mails go out, the
  names of the processes that count in memory, the avatars' moderator (`nil`: none), and what the sessions' side does
  for them (the tracker's from the database's sessions, `Running.sessions_context/1`; a context built without them, a
  test's, does nothing):

  - `refresh_sessions`: the live sessions read their setup again (a name or a part changed; `LiveSessions.refresh`)
  - `sessions_of`: the sessions each account is in, by its ID (`Directory.sessions_of/1`)
  - `renew_only_theirs`: the slots only this account plays get new passwords (`SlotRenewal`)
  - `running_created`, `running_created_by`: the running sessions each account created (`SessionSetupStore`)
  - `managed_by`: the sessions an account is a Session-Manager of, by their IDs (`/api/me`'s `manages`)
  """

  alias Randogeddon.Tracker.Accounts.BridgeKeys
  alias Randogeddon.Tracker.Accounts.LoginAttempts
  alias Randogeddon.Tracker.Accounts.Mailer
  alias Randogeddon.Tracker.Accounts.MailLimits
  alias Randogeddon.Tracker.Accounts.Moderator
  alias Randogeddon.Tracker.Accounts.OidcClient
  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.PendingLogins
  alias Randogeddon.Tracker.Accounts.SecretBox
  alias Randogeddon.Tracker.Accounts.SingleSignOn
  alias Randogeddon.Tracker.Config

  @enforce_keys [:config, :box, :mailer]
  defstruct [
    :config,
    :box,
    :mailer,
    login_attempts: LoginAttempts,
    mail_limits: MailLimits,
    pending_logins: PendingLogins,
    password_resets: PasswordResets,
    bridge_keys: BridgeKeys,
    single_sign_on: SingleSignOn,
    oidc_client: OidcClient,
    moderator: nil,
    refresh_sessions: &__MODULE__.no_refresh/0,
    sessions_of: &__MODULE__.no_sessions/0,
    renew_only_theirs: &__MODULE__.no_renewal/1,
    running_created: &__MODULE__.none_created/0,
    running_created_by: &__MODULE__.none_created_by/1,
    managed_by: &__MODULE__.none_managed/1
  ]

  @type t :: %__MODULE__{
          config: Config.t(),
          box: SecretBox.t(),
          mailer: Mailer.send_fun(),
          login_attempts: Agent.agent(),
          mail_limits: Agent.agent(),
          pending_logins: Agent.agent(),
          password_resets: Agent.agent(),
          bridge_keys: Agent.agent(),
          single_sign_on: Agent.agent(),
          oidc_client: GenServer.server(),
          moderator: Moderator.t() | nil,
          refresh_sessions: (-> any()),
          sessions_of: (-> %{optional(String.t()) => [String.t()]}),
          renew_only_theirs: (String.t() -> any()),
          running_created: (-> %{optional(String.t()) => non_neg_integer()}),
          running_created_by: (String.t() -> non_neg_integer()),
          managed_by: (String.t() -> [String.t()])
        }

  @doc """
  The context of `config`: its TOTP key (`TOTP_KEY`; raises without one, see `SecretBox.from/1`), its mail server, its
  moderator; `overrides` replace any field (tests).
  """
  @spec new(Config.t(), keyword()) :: t()
  def new(%Config{} = config, overrides \\ []) do
    box = Keyword.get_lazy(overrides, :box, fn -> box!(config) end)
    mailer = Keyword.get_lazy(overrides, :mailer, fn -> Mailer.for_config(config.mail) end)
    moderator = Keyword.get_lazy(overrides, :moderator, fn -> Moderator.of(config) end)
    given = [config: config, box: box, mailer: mailer, moderator: moderator]
    struct!(__MODULE__, given ++ Keyword.drop(overrides, [:box, :mailer, :moderator]))
  end

  defp box!(config) do
    case SecretBox.from(config.totp_key) do
      {:ok, box} -> box
      {:error, why} -> raise ArgumentError, why
    end
  end

  @doc false
  @spec no_refresh() :: :ok
  def no_refresh, do: :ok

  @doc false
  @spec no_sessions() :: %{}
  def no_sessions, do: %{}

  @doc false
  @spec no_renewal(String.t()) :: :ok
  def no_renewal(_account), do: :ok

  @doc false
  @spec none_created() :: %{}
  def none_created, do: %{}

  @doc false
  @spec none_created_by(String.t()) :: 0
  def none_created_by(_account), do: 0

  @doc false
  @spec none_managed(String.t()) :: []
  def none_managed(_account), do: []
end
