defmodule Randogeddon.Tracker.Sessions.SlotChanges do
  @moduledoc """
  A session's slots changed in the panel (SessionAdmin.kt's `setSlotPlayers` and `setDirect`): who plays one from now
  on, whether it is hosted, and whether Randogeddon runs its Minecraft server itself. Whoever loses a slot loses its
  connection: it gets a new password (`Randogeddon.Tracker.Sessions.SlotRenewals`).
  """

  require Logger

  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LockPlans
  alias Randogeddon.Tracker.Sessions.NewSession
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.SessionRequests
  alias Randogeddon.Tracker.Sessions.SlotRenewals
  alias Randogeddon.Tracker.State.Room

  @typedoc "How a slot is played: by these (names), open to all, hosted, its server run here."
  @type played :: %{names: [String.t()], open: boolean(), hosted: boolean(), direct: boolean()}

  @typedoc "Who changes it: acting as an Administrator or not, and their name for the log."
  @type by :: %{administrator: boolean(), name: String.t()}

  @doc """
  Whether someone who holds a slot's password `before` doesn't any more `now` (its tunnel key counted): a hosted slot
  whose server runs elsewhere has nobody among its players who holds it, one open to all every player of the session.
  """
  @spec lost?(played(), played()) :: boolean()
  def lost?(before, now), do: lost_holder?(holders(before), holders(now))

  defp holders(%{hosted: true, direct: false}), do: []
  defp holders(%{open: true}), do: :everyone
  defp holders(%{names: names}), do: names

  defp lost_holder?([], _now), do: false
  defp lost_holder?(_before, :everyone), do: false
  defp lost_holder?(:everyone, _now), do: true
  defp lost_holder?(before, now), do: Enum.any?(before, &(&1 not in now))

  @doc """
  Who plays session `id`'s slot `slot` now: `request`'s accounts, or every player of it (open); and whether it is
  hosted. Whoever loses the slot loses its connection: it gets a new password and the gateway closes its connections
  (they connect again with the new one). A slot no longer hosted loses its direct switch, its Minecraft server stops.
  The lock slot is nobody's: it is refused.
  """
  @spec set_players(SessionAdmin.t(), String.t(), String.t(), SessionRequests.slot_players(), String.t()) :: :ok
  def set_players(%SessionAdmin{} = admin, id, slot, request, actor) do
    live = LiveSessions.require!(admin.sessions, id)
    setup = setup!(live.setup)
    :ok = LockPlans.require_givable!(room(admin, id), slot)
    before = before(setup, slot)
    hosted = if request.hosted == nil, do: before.hosted, else: request.hosted
    {ids, names} = named!(request, setup)
    :ok = played!(slot, hosted or request.open, ids)
    now = %{names: names, open: request.open, hosted: hosted, direct: hosted and before.direct}
    # Someone named for it before who plays nothing in the session now still holds the open slots' passwords
    open = SlotRenewals.open_slots_to_renew(setup, slot, now)
    renewed = Enum.uniq(if(lost?(before, now), do: [slot | open], else: open))
    seed = live.record.seed_name

    if not SessionSetup.set_slot_players(seed, slot, ids, request.open), do: SessionProblemError.no_session!(id)

    try do
      :ok = set_hosted(admin, %{id: id, seed: seed, slot: slot}, before, now)
      :ok = SlotRenewals.renew(admin.client, id, seed, renewed)
    after
      # The database changed, whether the gateway could be told or not
      :ok = LiveSessions.refresh(admin.sessions)
    end

    Logger.info("#{actor} gave #{id}'s slot #{slot} to #{whom(now)}#{hosting(before, now)}#{passwords(renewed)}")
  end

  defp setup!(%Setup{} = setup), do: setup
  defp setup!(nil), do: refused!(409, :not_possible, [])

  # A slot that isn't hosted is played by someone, or by everyone
  defp played!(slot, false, []), do: refused!(400, :slot_without_player, slots: slot)
  defp played!(_slot, _hosted_or_open, _ids), do: :ok

  defp before(setup, slot) do
    %{
      names: Map.get(setup.worlds, slot, []),
      open: MapSet.member?(setup.open, slot),
      hosted: MapSet.member?(setup.hosted, slot),
      direct: MapSet.member?(setup.direct, slot)
    }
  end

  # The accounts it is given to, and what they are called in this session
  defp named!(request, setup) do
    accounts = Map.new(Users.accounts(), &{&1.id, &1.name})
    unknown = Enum.reject(request.user_ids, &Map.has_key?(accounts, &1))
    if unknown != [], do: refused!(400, :no_such_users, ids: Enum.join(unknown, ", "))
    ids = if request.open, do: [], else: Enum.uniq(request.user_ids)
    {ids, ids |> Enum.map(&(setup.members[&1] || accounts[&1])) |> Enum.reject(&is_nil/1) |> Enum.uniq()}
  end

  defp set_hosted(_admin, _slot, %{hosted: hosted}, %{hosted: hosted}), do: :ok

  defp set_hosted(admin, %{id: id, seed: seed, slot: slot}, before, now) do
    _set = SessionSetup.set_hosted(seed, slot, now.hosted)
    # No longer hosted: Randogeddon no longer runs its Minecraft server (its world stays)
    if before.direct and not now.hosted, do: stop_minecraft(admin.client, id, slot), else: :ok
  end

  defp whom(%{open: true}), do: "everyone"
  defp whom(%{names: []}), do: "nobody"
  defp whom(%{names: names}), do: Enum.join(names, ", ")

  defp hosting(%{hosted: hosted}, %{hosted: hosted}), do: ""
  defp hosting(_before, %{hosted: hosted}), do: if(hosted, do: ", hosted", else: ", no longer hosted")

  defp passwords([]), do: ""
  defp passwords(renewed), do: "; new passwords: #{renewed |> Enum.sort() |> Enum.join(", ")}"

  @doc """
  Randogeddon runs session `id`'s hosted Minecraft Dig slot `slot`'s server itself (`direct`), or no longer: only an
  Administrator switches it on (`administrator`); off, its server is stopped (its world stays).
  """
  @spec set_direct(SessionAdmin.t(), String.t(), String.t(), boolean(), by()) :: :ok
  def set_direct(%SessionAdmin{} = admin, id, slot, direct, by) do
    # Whoever may not is told so whatever the session: not whether it is there
    if direct and not by.administrator, do: refused!(403, :only_administrators, [])
    live = LiveSessions.require!(admin.sessions, id)
    hosted = live.setup != nil and MapSet.member?(live.setup.hosted, slot)
    dig = LockPlans.game_of(room(admin, id), slot) == NewSession.minecraft_dig()
    if not (hosted and dig), do: refused!(400, :not_possible, [])

    if not SessionSetup.set_direct(live.record.seed_name, slot, direct), do: SessionProblemError.no_session!(id)
    :ok = if direct, do: :ok, else: stop_minecraft(admin.client, id, slot)
    :ok = LiveSessions.refresh(admin.sessions)
    hosts = if direct, do: "hosts", else: "no longer hosts"
    Logger.info("#{by.name} #{hosts} #{id}'s Minecraft server of #{slot} here")
  end

  defp stop_minecraft(client, id, slot) do
    _stopped = GameServerClient.stop_minecraft(client, id, slot)
    :ok
  rescue
    problem -> Logger.debug("Could not stop #{id}'s Minecraft server of #{slot}: #{Exception.message(problem)}")
  end

  defp room(admin, id), do: Room.read(LiveSessions.room_json(admin.config, id))

  @spec refused!(pos_integer(), atom(), keyword()) :: no_return()
  defp refused!(status, problem, args), do: SessionProblemError.raise!(status, problem, args)
end
