defmodule Randogeddon.Tracker.Sessions.Connections do
  @moduledoc """
  What someone needs to connect to a session's game server (Accounts.kt's `SlotPasswords.of`): the slots they play with
  game and password (`own` ones and those open to all of its players), then its hosted slots: for who runs the session
  (its Session-Managers, an Administrator) all of them, with their passwords (to set the game's server up); for a
  player the ones open to all and the ones naming them, without. A Minecraft server that Randogeddon runs itself has a
  key for the bridge's tunnel to it. A slot still locked has neither password nor key until its key is found; the lock
  slot is nobody's.

  Never logged, and only for the one who asks: `of/4` reads and makes the passwords, `slots/2` is the rule alone.
  """

  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Core.TunnelKeys
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.NewSession
  alias Randogeddon.Tracker.Sessions.SlotPasswordsWatch
  alias Randogeddon.Tracker.State.Room

  @typedoc "One slot someone may connect as (shared's `MySlot`); `password`, `tunnel`: empty where they get none."
  @type my_slot :: %{
          name: String.t(),
          game: String.t(),
          password: String.t(),
          hosted: boolean(),
          locked: boolean(),
          tunnel: String.t()
        }

  @typedoc "What the rule goes by: the seed's passwords and games by slot, the slots still locked, and who asks."
  @type known :: %{
          passwords: %{optional(String.t()) => String.t()},
          games: %{optional(String.t()) => String.t()},
          locked: [String.t()],
          person: String.t() | nil,
          manages: boolean()
        }

  @doc """
  The slots of the session `live` (of the live sessions `sessions`, its files in `config`'s data directory) that `user`
  may connect as; none while its room.json isn't there.
  """
  @spec of(atom(), Config.t(), LiveSession.t(), User.t()) :: [my_slot()]
  def of(sessions, %Config{} = config, %LiveSession{} = live, %User{} = user) do
    case Room.read(LiveSessions.room_json(config, live.id)) do
      nil ->
        []

      room ->
        slots(live, %{
          passwords: room |> SlotPasswordsWatch.passwords() |> SlotPasswordsWatch.without_lock_slots(room),
          games: Map.new(Room.players(room), &{&1.name, &1.game}),
          locked: LiveViews.locked_slots(sessions, live),
          person: LiveSession.person_of(live, user),
          manages: LiveSession.managed_by?(live, user)
        })
    end
  end

  @doc "The slots of `live` that `known`'s person gets: the ones they play, then the hosted ones."
  @spec slots(LiveSession.t(), known()) :: [my_slot()]
  def slots(%LiveSession{} = live, known) do
    hosted = hosted(live)
    own = live |> LiveSession.played_by(known.person) |> Enum.reject(&(&1 in hosted))
    shown = if known.manages, do: hosted, else: LiveSession.hosted_for(live, known.person)
    direct = direct(live)

    Enum.flat_map(own, &own_slot(&1, known)) ++ Enum.flat_map(shown, &hosted_slot(&1, known, &1 in direct))
  end

  defp hosted(%LiveSession{setup: %Setup{hosted: hosted}}), do: Enum.sort(hosted)
  defp hosted(%LiveSession{}), do: []

  defp direct(%LiveSession{setup: %Setup{direct: direct}}), do: Enum.to_list(direct)
  defp direct(%LiveSession{}), do: []

  # None for a slot without a password (the lock slot, one the seed doesn't have)
  defp own_slot(slot, known) do
    case known.passwords do
      %{^slot => password} -> [%{slot(slot, known) | password: unlocked(slot, known, password)}]
      _none -> []
    end
  end

  defp hosted_slot(slot, known, direct) do
    case known.passwords do
      %{^slot => password} ->
        shown = if known.manages, do: unlocked(slot, known, password), else: ""
        [%{slot(slot, known) | password: shown, hosted: true, tunnel: tunnel(slot, known, direct, password)}]

      _none ->
        []
    end
  end

  defp slot(slot, known) do
    %{
      name: slot,
      game: Map.get(known.games, slot, ""),
      password: "",
      hosted: false,
      locked: slot in known.locked,
      tunnel: ""
    }
  end

  defp unlocked(slot, known, password), do: if(slot in known.locked, do: "", else: password)

  # Its Minecraft server run here: the bridge's tunnel to it for everyone who gets the slot
  defp tunnel(slot, known, direct, password) do
    if direct and known.games[slot] == NewSession.minecraft_dig() and slot not in known.locked,
      do: TunnelKeys.minecraft_tunnel_key(password, slot),
      else: ""
  end
end
