defmodule Randogeddon.Tracker.Sessions.SlotRenewals do
  @moduledoc """
  New passwords for slots someone may not play any more (SlotRenewals.kt): a slot's after it was given to others
  (`open_slots_to_renew/3` for the ones open to all), and those only one account plays once it is kept out or deleted
  (`renew_only_theirs/3`, the accounts' seam `renew_only_theirs`). The gateway closes a renewed slot's connections;
  its players connect again with the new password.

  The passwords themselves are never logged.
  """

  require Logger

  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Tracker.Accounts.PasswordGenerator
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerUnavailableError
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions

  @typedoc "How a slot is played from now on: by these (names), open to all, hosted, its server run here."
  @type after_change :: %{names: [String.t()], open: boolean(), hosted: boolean(), direct: boolean()}

  @doc """
  Session `id`'s `slots` (of the seed `seed`) get new passwords, and the gateway closes their connections. Every one
  is renewed and every one told; the first `GameServerUnavailableError` is raised after that.
  """
  @spec renew(GameServerClient.t(), String.t(), String.t(), [String.t()]) :: :ok
  def renew(client, id, seed, slots) do
    Enum.each(slots, &SlotPasswords.renew(seed, &1, PasswordGenerator.generate()))

    case Enum.flat_map(slots, &disconnect(client, id, &1)) do
      [] -> :ok
      [first | _others] -> raise first
    end
  end

  defp disconnect(client, id, slot) do
    :ok = GameServerClient.disconnect_slot(client, id, slot)
    []
  rescue
    unavailable in GameServerUnavailableError -> [unavailable]
  end

  # Whether a client connects as `slot` with its password: not a hosted slot whose server runs elsewhere
  defp connected?(slot, hosted, direct), do: not MapSet.member?(hosted, slot) or MapSet.member?(direct, slot)

  @doc """
  The slots open to all of `setup`'s session whose password its players hold, to be renewed when its slot `slot` is
  played as `now` says from now on: all of them if someone named for `slot` before plays nothing in the session then
  (they still hold those passwords); else none.
  """
  @spec open_slots_to_renew(Setup.t(), String.t(), after_change()) :: [String.t()]
  def open_slots_to_renew(%Setup{worlds: worlds} = setup, slot, now) do
    playing = worlds |> Map.put(slot, now.names) |> Map.values() |> List.flatten()

    if Enum.all?(Map.get(worlds, slot, []), &(&1 in playing)) do
      []
    else
      hosted = switched(setup.hosted, slot, now.hosted)
      direct = switched(setup.direct, slot, now.direct)
      setup.open |> switched(slot, now.open) |> Enum.filter(&connected?(&1, hosted, direct)) |> Enum.sort()
    end
  end

  defp switched(slots, slot, true), do: MapSet.put(slots, slot)
  defp switched(slots, slot, false), do: MapSet.delete(slots, slot)

  @doc """
  The slots of `setup`'s session whose password only the account `account` holds: those naming nobody but it, and the
  ones open to all if no other player (with an account still) is left. A slot others play too isn't among them.
  """
  @spec slots_only_of(Setup.t() | nil, String.t()) :: [String.t()]
  def slots_only_of(nil, _account), do: []

  def slots_only_of(%Setup{members: members} = setup, account) do
    case Map.get(members, account) do
      nil -> []
      name -> Enum.sort(own(setup, name) ++ alone(setup, account))
    end
  end

  defp own(setup, name) do
    for {slot, names} <- setup.worlds,
        Enum.uniq(names) == [name],
        not MapSet.member?(setup.open, slot),
        connected?(slot, setup.hosted, setup.direct),
        do: slot
  end

  defp alone(setup, account) do
    others = setup.members |> Map.keys() |> Enum.reject(&(&1 == account or MapSet.member?(setup.deleted, &1)))
    if others == [], do: Enum.filter(setup.open, &connected?(&1, setup.hosted, setup.direct)), else: []
  end

  @doc """
  An account that can't play any more (kept out, or deleted) leaves the running sessions with nothing to connect: the
  slots only it plays get new passwords and the gateway closes their connections. A session it fails for is logged
  (the account by its ID), and the next one goes on.
  """
  @spec renew_only_theirs(atom(), GameServerClient.t(), String.t()) :: :ok
  def renew_only_theirs(sessions, client, account) do
    sessions
    |> LiveSessions.all()
    |> Enum.reject(&LiveSession.finished?/1)
    |> Enum.each(&renew_theirs(client, &1, account, slots_only_of(&1.setup, account)))
  end

  defp renew_theirs(_client, _live, _account, []), do: :ok

  defp renew_theirs(client, live, account, slots) do
    :ok = renew(client, live.id, live.record.seed_name, slots)
    Logger.info("The slots only #{account} played in #{live.id} have new passwords: #{Enum.join(slots, ", ")}")
  rescue
    problem ->
      Logger.warning(
        "Could not renew the passwords of the slots only #{account} played in #{live.id}: #{Exception.message(problem)}"
      )
  end
end
