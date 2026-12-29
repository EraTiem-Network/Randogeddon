defmodule Randogeddon.Tracker.Accounts.OidcError do
  @moduledoc "A token or an answer of the provider was refused: why, for the log."

  defexception [:message]

  @type t :: %__MODULE__{message: String.t()}
end
