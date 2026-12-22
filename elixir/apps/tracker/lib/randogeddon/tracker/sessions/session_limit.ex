defmodule Randogeddon.Tracker.Sessions.SessionLimit do
  @moduledoc """
  How many running sessions of their own a user may have at once (SessionLimit.kt): the account's own number if an
  Administrator gave it one, else the default (the setting, `Randogeddon.Tracker.Web.MeRoute.default_limit/0`). It
  counts the sessions someone created, while they run; whose Session-Manager they are doesn't matter. Asked when a
  session is created, and when one is reopened (for its creator: a later step). Administrators have no limit, and what
  they do isn't held against anyone's.
  """

  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Web.MeRoute

  defmodule Standing do
    @moduledoc """
    Where an account stands (SessionLimit.kt's `Standing`): its name, its `running` sessions, its `limit`, and whether
    it has none (`unlimited`, an Administrator).
    """

    @enforce_keys [:name, :running, :limit, :unlimited]
    defstruct [:name, :running, :limit, :unlimited]

    @type t :: %__MODULE__{
            name: String.t() | nil,
            running: non_neg_integer(),
            limit: integer(),
            unlimited: boolean()
          }

    @doc "They can't have one more running session (`SessionLimit.at_limit?/2`, unless unlimited)."
    @spec reached?(t()) :: boolean()
    def reached?(%__MODULE__{} = standing), do: not standing.unlimited and standing.running >= standing.limit

    @doc "How many more they may have; `nil`: as many as they like."
    @spec left(t()) :: non_neg_integer() | nil
    def left(%__MODULE__{unlimited: true}), do: nil

    def left(%__MODULE__{limit: limit, running: running}) when is_integer(limit) and is_integer(running),
      do: max(limit - running, 0)
  end

  @doc "Whether someone with `running` running sessions of their own is at the `limit` (can't have one more)."
  @spec at_limit?(non_neg_integer(), integer()) :: boolean()
  def at_limit?(running, limit), do: running >= limit

  @doc "The default for accounts without a number of their own."
  @spec default() :: integer()
  def default, do: MeRoute.default_limit()

  @doc "Where `user_id` stands; `nil`: no such account (any more)."
  @spec of(String.t()) :: Standing.t() | nil
  def of(user_id) do
    case Users.account(user_id) do
      nil ->
        nil

      account ->
        limit = account.session_limit || default()
        running = SessionSetup.running_created_by(user_id)
        %Standing{name: account.name, running: running, limit: limit, unlimited: account.administrator}
    end
  end
end
