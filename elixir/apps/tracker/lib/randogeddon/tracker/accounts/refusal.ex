defmodule Randogeddon.Tracker.Accounts.Refusal do
  @moduledoc """
  A refusal (shared Problem.kt's `Refusal`): its problem, as an atom of `Problem`'s name in small letters
  (`:name_taken` for `NAME_TAKEN`), with the values its words need by name (`args`, as text), and `detail`: what
  another program said, shown as it is under the words. The words themselves (`ProblemTexts`, English and German) come
  with the routes that answer with them.
  """

  @enforce_keys [:problem]
  defstruct [:problem, args: %{}, detail: nil]

  @type t :: %__MODULE__{problem: atom(), args: %{optional(String.t()) => String.t()}, detail: String.t() | nil}

  @doc """
  `problem` with its values by name, e.g. `Refusal.of(:name_taken, name: name)`; a value is taken as text (`nil` as
  `null`, as Kotlin's `toString` has it).
  """
  @spec of(atom(), keyword() | map(), String.t() | nil) :: t()
  def of(problem, args \\ [], detail \\ nil) do
    texts = Map.new(args, fn {name, value} -> {to_string(name), text(value)} end)
    %__MODULE__{problem: problem, args: texts, detail: detail}
  end

  @doc "The problem's code as the API gives it (`NAME_TAKEN`)."
  @spec code(t()) :: String.t()
  def code(%__MODULE__{problem: problem}), do: problem |> Atom.to_string() |> String.upcase()

  defp text(nil), do: "null"
  defp text(value) when is_binary(value), do: value
  defp text(value), do: to_string(value)
end
