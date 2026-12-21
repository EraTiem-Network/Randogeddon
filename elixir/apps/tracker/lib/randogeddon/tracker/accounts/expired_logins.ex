defmodule Randogeddon.Tracker.Accounts.ExpiredLogins do
  @moduledoc """
  Every 6 hours (the first time at once) the logins that ran out (`LoginService.clean_up/0`) and the password reset
  links that did (`PasswordResets.clean_up/0`) go from the database (Installs.kt's `logins.cleanUp` and
  `passwordResets.cleanUp` loops). A failed run is logged and tried again at the next.
  """

  use GenServer

  require Logger

  alias Randogeddon.Tracker.Accounts.LoginService
  alias Randogeddon.Tracker.Accounts.PasswordResets

  @every_ms 6 * 60 * 60 * 1000

  @doc "Starts the schedule; `name:` its name (default: this module's)."
  @spec start_link(keyword()) :: GenServer.on_start()
  def start_link(options \\ []) do
    GenServer.start_link(__MODULE__, :ok, name: Keyword.get(options, :name, __MODULE__))
  end

  @impl GenServer
  @spec init(:ok) :: {:ok, :ok}
  def init(:ok) do
    send(self(), :run)
    {:ok, :ok}
  end

  @impl GenServer
  @spec handle_info(:run, :ok) :: {:noreply, :ok}
  def handle_info(:run, state) do
    _ = attempt("remove the expired logins", &LoginService.clean_up/0)
    _ = attempt("remove the password reset links that ran out", &PasswordResets.clean_up/0)
    _ = Process.send_after(self(), :run, @every_ms)
    {:noreply, state}
  end

  defp attempt(what, work) do
    work.()
  rescue
    error -> Logger.warning("Could not #{what}: #{Exception.message(error)}")
  end
end
