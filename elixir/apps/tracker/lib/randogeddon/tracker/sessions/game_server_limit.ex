defmodule Randogeddon.Tracker.Sessions.GameServerLimit do
  @moduledoc """
  How many game servers may run at once, of every session (GameServerLimit.kt): the Administrators' setting
  (`game_servers`; 0: no limit). Asked before a session is created (`NewSession`), before a game server starts from the
  panel (`Randogeddon.Tracker.Web.ManageRoutes`), and when a session is reopened (`SessionLifecycle`); the gateway
  keeps to it too (for a start that doesn't come through here, and at its own start).
  """

  alias Randogeddon.Core.Stores.AppSettings
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.SessionProblemError

  @doc "Whether one more game server may start: `running` others run, `limit` may (0: no limit)."
  @spec room_for_one_more?(non_neg_integer(), non_neg_integer()) :: boolean()
  def room_for_one_more?(running, limit), do: limit == 0 or running < limit

  @doc "The setting."
  @spec limit() :: non_neg_integer()
  def limit, do: AppSettings.game_servers()

  @doc """
  Refuses (409, `SERVERS_IN_USE`) when as many game servers run as may: those of the gateway (`client`) but session
  `id`'s (it may run already, as at a restart), and `starting` more that are about to (sessions being created).
  `limit` is the setting's value (`limit/0`, read here when not given).
  """
  @spec check(GameServerClient.t(), String.t() | nil, non_neg_integer(), non_neg_integer() | nil) :: :ok
  def check(client, id, starting \\ 0, limit \\ nil) do
    case limit || limit() do
      0 -> :ok
      max -> room!(client, id, starting, max)
    end
  end

  defp room!(client, id, starting, max) do
    running = client |> GameServerClient.sessions() |> Enum.count(&(&1.port != nil and &1.id != id))

    if room_for_one_more?(running + starting, max),
      do: :ok,
      else: SessionProblemError.raise!(409, :servers_in_use, capacity: max)
  end
end
