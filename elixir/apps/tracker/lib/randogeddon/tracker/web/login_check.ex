defmodule Randogeddon.Tracker.Web.LoginCheck do
  @moduledoc """
  What the login guards ask about a login (Accounts.kt's `LoginCheck`): whose a cookie's token is, why a user's login
  can't act as an Administrator, whether they see a session and their part in it. Functions, so a test gives its own
  (as Kotlin's tests give an object of their own).

  Which sessions a user sees and their part in each are the sessions' (`Randogeddon.Tracker.Sessions.Directory`,
  `LoginService`'s `maySee`/`roleIn`): the database's until the live sessions come. A check built by hand without them
  (a test's) has an Administrator see every session and nobody a part in one.
  """

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.Directory

  @enforce_keys [:user_of, :administrator_problem]
  defstruct [
    :user_of,
    :administrator_problem,
    may_see: &__MODULE__.administrators_see/2,
    role_in: &__MODULE__.no_role/2
  ]

  @type t :: %__MODULE__{
          user_of: (String.t() -> User.t() | nil),
          administrator_problem: (User.t() -> Refusal.t() | nil),
          may_see: (User.t(), String.t() -> boolean()),
          role_in: (User.t(), String.t() -> String.t() | nil)
        }

  @doc """
  The tracker's own: the logins of the database (`LoginService.user_of/1`), the Administrators' rule of `config`
  (single sign-on, else `ADMIN_PASSWORD_LOGIN` with two-factor login, else none), the parts in the sessions of
  `sessions`.
  """
  @spec of(Config.t(), Directory.t()) :: t()
  def of(%Config{} = config, sessions \\ Directory.stored()) do
    provider = config.oidc && config.oidc.name
    password_login = config.admin_password_login

    %__MODULE__{
      user_of: &LoginService.user_of/1,
      administrator_problem: &LoginService.admin_login_problem(&1, provider, password_login),
      may_see: &Directory.may_see?(sessions, &1, &2),
      role_in: &Directory.role_in(sessions, &1, &2)
    }
  end

  @doc false
  @spec administrators_see(User.t(), String.t()) :: boolean()
  def administrators_see(%User{administrator: administrator}, _id), do: administrator

  @doc false
  @spec no_role(User.t(), String.t()) :: nil
  def no_role(_user, _id), do: nil
end
