defmodule Randogeddon.Tracker.Accounts.AutoDelete do
  @moduledoc """
  When an account is deleted by itself (shared Accounts.kt's `AutoDelete`): this long after the end of the user's last
  session (or the sign-up, without one), or never. The user is told 14 days before. Stored by its code.
  """

  @periods [
    {"2w", 14, "2 weeks"},
    {"4w", 28, "4 weeks"},
    {"3m", 91, "3 months"},
    {"6m", 182, "6 months"},
    {"1y", 365, "1 year"},
    {"never", nil, "Never"}
  ]

  @codes Enum.map(@periods, &elem(&1, 0))

  @type code :: String.t()

  @doc "Every period's code, in their order."
  @spec codes() :: [code()]
  def codes, do: @codes

  @doc "The period of `code`; `never` for anything else."
  @spec of(String.t() | nil) :: code()
  def of(code) when code in @codes, do: code
  def of(_code), do: "never"

  @doc "Whether `code` is a period's."
  @spec valid?(term()) :: boolean()
  def valid?(code), do: code in @codes

  @doc "How many days the period has; `nil`: never."
  @spec days(String.t() | nil) :: pos_integer() | nil
  def days(code), do: Enum.find_value(@periods, fn {own, days, _label} -> if own == of(code), do: days end)

  @doc "Its English label (`3 months`)."
  @spec label(String.t() | nil) :: String.t()
  def label(code), do: Enum.find_value(@periods, fn {own, _days, label} -> if own == of(code), do: label end)
end
