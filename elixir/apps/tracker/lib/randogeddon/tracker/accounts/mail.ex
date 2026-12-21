defmodule Randogeddon.Tracker.Accounts.Mail do
  @moduledoc """
  A plain-text mail to one address (Mail.kt's `Mail`). `about`: whose it is, for the log in place of the address (the
  account's name, or its ID); empty: nobody's in particular.
  """

  @enforce_keys [:to, :subject, :text]
  defstruct [:to, :subject, :text, about: ""]

  @type t :: %__MODULE__{to: String.t(), subject: String.t(), text: String.t(), about: String.t()}
end
