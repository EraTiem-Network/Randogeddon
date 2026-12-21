defmodule Randogeddon.Tracker.Accounts.AccountProblemError do
  @moduledoc """
  An account step refused (AccountService.kt's `AccountProblem`): the HTTP status to answer with (as a number) and why
  (`Refusal`). Raised by the services as Kotlin throws it; the routes turn it into their answer.
  """

  alias Randogeddon.Tracker.Accounts.Refusal

  defexception [:status, :refusal]

  @type t :: %__MODULE__{status: pos_integer(), refusal: Refusal.t()}

  @impl true
  def message(%__MODULE__{status: status, refusal: refusal}) do
    "#{status} #{Refusal.code(refusal)}" <> if(refusal.args == %{}, do: "", else: " #{inspect(refusal.args)}")
  end

  @doc "Raises the problem `problem` (an atom, or a `Refusal`) with `status`, without values."
  @spec raise!(pos_integer(), atom() | Refusal.t()) :: no_return()
  def raise!(status, problem), do: raise!(status, problem, [])

  @doc "Raises the problem `problem` (an atom, or a `Refusal`) with `status` and the problem's values `args`."
  @spec raise!(pos_integer(), atom() | Refusal.t(), keyword()) :: no_return()
  def raise!(status, %Refusal{} = refusal, _args), do: raise(__MODULE__, status: status, refusal: refusal)

  def raise!(status, problem, args) when is_atom(problem) do
    raise __MODULE__, status: status, refusal: Refusal.of(problem, args)
  end
end
