defmodule Randogeddon.Tracker.Accounts.SsoRefusedError do
  @moduledoc """
  A login through the provider that didn't work (SingleSignOn.kt's `SsoRefused`): why, as a `Refusal`. The callback's
  route turns it into the login page with the problem's words.
  """

  alias Randogeddon.Tracker.Accounts.Refusal

  defexception [:refusal]

  @type t :: %__MODULE__{refusal: Refusal.t()}

  @impl true
  def message(%__MODULE__{refusal: refusal}), do: Refusal.code(refusal)

  @doc "Raises the refusal of `problem` without values."
  @spec raise!(atom()) :: no_return()
  def raise!(problem), do: raise!(problem, [])

  @doc "Raises the refusal of `problem` with its values."
  @spec raise!(atom(), keyword()) :: no_return()
  def raise!(problem, args), do: raise(__MODULE__, refusal: Refusal.of(problem, args))
end
