defmodule Randogeddon.Core.DatabaseError do
  @moduledoc """
  A failure of the database: PostgreSQL's state (`sqlstate`) and its words, without its details, which can name a
  row's values (an address, a password) that don't belong in a log (Database.kt's `withoutStatements`).
  """

  defexception [:message, :sqlstate]

  @type t :: %__MODULE__{message: String.t(), sqlstate: String.t() | nil}

  @doc "`error` (Postgrex's, DBConnection's) without what PostgreSQL's details and the statements name."
  @spec from(Exception.t()) :: t()
  def from(%__MODULE__{} = error), do: error

  def from(%Postgrex.Error{postgres: %{} = postgres}) do
    %__MODULE__{message: to_string(postgres[:message] || "PostgreSQL refused it"), sqlstate: postgres[:pg_code]}
  end

  def from(%Postgrex.Error{message: message}), do: %__MODULE__{message: to_string(message || "Postgrex failed")}

  def from(error), do: %__MODULE__{message: "#{inspect(error.__struct__)}: #{Exception.message(error)}"}
end
