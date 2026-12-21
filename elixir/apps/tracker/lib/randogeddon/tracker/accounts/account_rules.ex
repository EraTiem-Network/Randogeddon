defmodule Randogeddon.Tracker.Accounts.AccountRules do
  @moduledoc """
  The rules the accounts' services share (AccountService.kt's `providerOf`, `requireOwn`, `nameProblem` and its
  `reason`): what the provider manages of an account, what a name may be, what a reason an Administrator gives is.
  """

  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.AccountProblemError
  alias Randogeddon.Tracker.Accounts.Refusal
  alias Randogeddon.Tracker.Accounts.Text
  alias Randogeddon.Tracker.Accounts.UnwantedWords
  alias Randogeddon.Tracker.Accounts.UserNames
  alias Randogeddon.Tracker.Config

  # The longest reason an Administrator gives (shared AccountActionRequest.MAX_REASON)
  @max_reason 200

  @doc "The longest reason."
  @spec max_reason() :: pos_integer()
  def max_reason, do: @max_reason

  @doc "The provider that manages `user`'s account: with single sign-on, an Administrator's; `nil`: they manage it."
  @spec provider_of(Config.t(), User.t() | map()) :: Config.Oidc.t() | nil
  def provider_of(%Config{oidc: oidc}, user), do: if(oidc != nil and user.administrator, do: oidc)

  @doc """
  Refuses (403, `managed_by_sso`) to change what the provider manages of `user`'s account: their name, password,
  address and second factor.
  """
  @spec require_own!(Config.t(), User.t()) :: :ok
  def require_own!(config, user) do
    case provider_of(config, user) do
      nil -> :ok
      provider -> AccountProblemError.raise!(403, :managed_by_sso, provider: provider.name)
    end
  end

  @doc "What's wrong with `name` as a user's name: its form (`UserNames`), or a word nobody should be called here."
  @spec name_problem(String.t()) :: Refusal.t() | nil
  def name_problem(name) do
    cond do
      refusal = UserNames.problem(name) -> refusal
      UnwantedWords.hit?(name) -> Refusal.of(:name_unwanted)
      true -> nil
    end
  end

  @doc """
  A reason as it is kept and told: one line, without control characters; `nil` if there is none. Raises
  `AccountProblemError` (400, `reason_too_long`) past 200 characters.
  """
  @spec reason!(String.t() | nil) :: String.t() | nil
  def reason!(text) do
    reason = (text || "") |> String.replace(~r/[\x00-\x1F\x7F-\x9F]/u, " ") |> String.trim()

    cond do
      reason == "" -> nil
      Text.units(reason) > @max_reason -> AccountProblemError.raise!(400, :reason_too_long, max: @max_reason)
      true -> reason
    end
  end
end
