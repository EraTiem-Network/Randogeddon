defmodule Randogeddon.Tracker.State.SessionState do
  @moduledoc """
  The aggregated session, fed with the packets of the Archipelago network protocol: a pure value, each change a new
  one. Its version counts every change (the web layer pushes a new summary when it changes). The packets come decoded
  (`Randogeddon.Tracker.State.Model.decode/1`); the events kept of the game server come as they are kept
  (`on_server_event/5`).

  Beside it: what the feed hears (`Feed`), names (`Names`), the logics' questions and answers (`Logic`), what the
  cheats and the routes ask (`Queries`), the summary and a slot's details (`Output`), the baseline kept (`Kept`). Sets
  are maps to `true` (`IdSet`); the feed is kept newest first, its last 500 lines (`events`); `unkept` are the lines
  not yet written to the database, also newest first (`nil`: they aren't written).
  """

  require Logger

  alias Randogeddon.Tracker.State.Feed
  alias Randogeddon.Tracker.State.IdSet
  alias Randogeddon.Tracker.State.Lines
  alias Randogeddon.Tracker.State.Lines.SlotHint
  alias Randogeddon.Tracker.State.Model
  alias Randogeddon.Tracker.State.Player
  alias Randogeddon.Tracker.State.PlayerText
  alias Randogeddon.Tracker.State.Room
  alias Randogeddon.Tracker.State.Views.FeedEvent

  @max_events 500
  # The longest chat line and alias the feed shows (`PlayerText`); a longer one is cut
  @max_chat 500
  @max_alias 32

  defmodule Hint do
    @moduledoc "One of Archipelago's hints as the data storage has it (`_read_hints_`)."

    @enforce_keys [:receiving_player, :finding_player, :location, :item]
    defstruct [
      :receiving_player,
      :finding_player,
      :location,
      :item,
      found: false,
      entrance: "",
      item_flags: 0,
      status: 0
    ]

    @type t :: %__MODULE__{
            receiving_player: integer(),
            finding_player: integer(),
            location: integer(),
            item: integer(),
            found: boolean(),
            entrance: String.t(),
            item_flags: integer(),
            status: integer()
          }
  end

  @enforce_keys [:clock, :started_at]
  # A map past 32 keys is a hash map: a state per session, no hot path
  # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
  defstruct [
    :clock,
    :started_at,
    version: 0,
    connected: false,
    seed_name: nil,
    server_version: nil,
    generator_version: nil,
    hint_cost: nil,
    check_points: 1,
    players: %{},
    groups: %{},
    events: [],
    unkept: nil,
    hints: %{},
    slot_hints: %{},
    order: 0,
    item_names: %{},
    location_names: %{},
    event_seq: 0,
    progression_placements: %{},
    scouted: %{},
    lock_slots: %{},
    deaths: 0,
    trap_links: 0,
    server_cursor: 0,
    saved: nil,
    locks: [],
    key_locations: %{},
    lock_scouted: %{},
    handouts_sent: %{},
    handouts_shown: %{},
    unlocked_by_server: %{},
    cheat_sends: %{}
  ]

  @typedoc "Where a hint is: the slot whose world holds it and the location."
  @type hint_key :: {integer(), integer()}

  @type t :: %__MODULE__{
          clock: (-> integer()),
          started_at: integer(),
          version: integer(),
          connected: boolean(),
          seed_name: String.t() | nil,
          server_version: String.t() | nil,
          generator_version: String.t() | nil,
          hint_cost: integer() | nil,
          check_points: integer(),
          players: %{optional(integer()) => Player.t()},
          groups: %{optional(integer()) => {String.t(), String.t()}},
          events: [FeedEvent.t()],
          unkept: [FeedEvent.t()] | nil,
          hints: %{optional(hint_key()) => {integer(), Hint.t()}},
          slot_hints: %{optional(hint_key()) => {integer(), SlotHint.t()}},
          order: integer(),
          item_names: %{optional(String.t()) => %{optional(integer()) => String.t()}},
          location_names: %{optional(String.t()) => %{optional(integer()) => String.t()}},
          event_seq: integer(),
          progression_placements: %{optional(integer()) => %{optional(integer()) => integer()}},
          scouted: IdSet.t(),
          lock_slots: IdSet.t(),
          deaths: integer(),
          trap_links: integer(),
          server_cursor: integer(),
          saved: map() | nil,
          locks: [{String.t(), [String.t()]}],
          key_locations: %{optional(integer()) => String.t()},
          lock_scouted: %{optional(integer()) => Model.NetworkItem.t()},
          handouts_sent: IdSet.t(),
          handouts_shown: IdSet.t(),
          unlocked_by_server: IdSet.t(),
          cheat_sends: %{optional(integer()) => IdSet.t()}
        }

  @doc "A new state; `clock` gives the time (epoch ms), its start is now."
  @spec new((-> integer())) :: t()
  def new(clock \\ fn -> System.system_time(:millisecond) end) do
    %__MODULE__{clock: clock, started_at: clock.()}
  end

  @doc "The time now, by its clock."
  @spec now(t()) :: integer()
  def now(%__MODULE__{clock: clock}), do: clock.()

  @doc "The most events the feed has in memory."
  @spec max_events() :: 500
  def max_events, do: @max_events

  @doc "The feed's events, oldest first."
  @spec events(t()) :: [FeedEvent.t()]
  def events(%__MODULE__{events: events}), do: Enum.reverse(events)

  @doc "The players, by slot."
  @spec players(t()) :: [Player.t()]
  def players(%__MODULE__{players: players}), do: players |> Map.values() |> Enum.sort_by(& &1.slot)

  @doc "Archipelago's hints, in the order they came."
  @spec hints(t()) :: [Hint.t()]
  def hints(%__MODULE__{hints: hints}), do: ordered(hints)

  @doc "The copies hinted by their slot alone, in the order they came."
  @spec slot_hints(t()) :: [SlotHint.t()]
  def slot_hints(%__MODULE__{slot_hints: hints}), do: ordered(hints)

  defp ordered(entries), do: entries |> Map.values() |> Enum.sort() |> Enum.map(&elem(&1, 1))

  @doc "One change more."
  @spec touch(t()) :: t()
  def touch(%__MODULE__{} = s), do: %{s | version: s.version + 1}

  @doc "Whether the tracker's own connection is up (a change)."
  @spec set_connected(t(), boolean()) :: t()
  def set_connected(%__MODULE__{} = s, connected), do: touch(%{s | connected: connected})

  @doc "`slot`'s player (`nil`: not known)."
  @spec player(t(), integer()) :: Player.t() | nil
  def player(%__MODULE__{players: players}, slot), do: Map.get(players, slot)

  @doc "`slot`'s player changed by `fun`, where there is one."
  @spec update_player(t(), integer(), (Player.t() -> Player.t())) :: t()
  def update_player(%__MODULE__{} = s, slot, fun) do
    case Map.fetch(s.players, slot) do
      {:ok, player} -> %{s | players: Map.put(s.players, slot, fun.(player))}
      :error -> s
    end
  end

  @doc "Every player changed by `fun`."
  @spec update_players(t(), (Player.t() -> Player.t())) :: t()
  def update_players(%__MODULE__{} = s, fun), do: %{s | players: Map.new(s.players, fn {k, p} -> {k, fun.(p)} end)}

  # [slot]'s player, added if it isn't known yet
  defp add_player(s, slot, name, game) do
    if Map.has_key?(s.players, slot) do
      s
    else
      locks = if Model.lock_game?(game), do: IdSet.put(s.lock_slots, slot), else: s.lock_slots
      %{s | players: Map.put(s.players, slot, Player.new(slot, name, game)), lock_slots: locks}
    end
  end

  defp reset(s, seed) do
    %{
      s
      | seed_name: seed,
        server_version: nil,
        generator_version: nil,
        hint_cost: nil,
        players: %{},
        groups: %{},
        events: [],
        unkept: s.unkept && [],
        hints: %{},
        slot_hints: %{},
        item_names: %{},
        location_names: %{},
        locks: [],
        key_locations: %{},
        lock_scouted: %{},
        handouts_sent: %{},
        handouts_shown: %{},
        cheat_sends: %{},
        event_seq: 0,
        deaths: 0,
        trap_links: 0,
        progression_placements: %{},
        scouted: %{},
        lock_slots: %{}
    }
  end

  @doc "Forgets the session (it was deleted in the admin panel): the dashboard is empty until the next seed."
  @spec clear(t()) :: t()
  def clear(%__MODULE__{} = s), do: s |> reset(nil) |> set_connected(false) |> touch()

  @doc """
  The seed and its slots from the game server's `room.json`, before any connection: the events are replayed onto
  them. Another seed than the one known: nothing.
  """
  @spec prepare(t(), Room.t()) :: t()
  def prepare(%__MODULE__{} = s, %Room{seed_name: seed}) when is_nil(seed), do: s

  def prepare(%__MODULE__{seed_name: known} = s, %Room{seed_name: seed}) when not is_nil(known) and known != seed,
    do: s

  def prepare(%__MODULE__{} = s, %Room{} = room) do
    room.slots
    |> Enum.reduce(%{s | seed_name: room.seed_name}, &prepare_slot/2)
    |> touch()
  end

  defp prepare_slot(slot, s) do
    cond do
      slot.type == Model.group_type() ->
        %{s | groups: Map.put_new(s.groups, slot.slot, {slot.name, slot.game})}

      slot.type == Model.player_type() ->
        add_player(s, slot.slot, slot.name, slot.game)

      true ->
        s
    end
  end

  # ------------------------------------------------------------------------------------------------------- packets

  @doc "`RoomInfo`; also whether it is another seed than before (the state was reset then)."
  @spec on_room_info(t(), Model.packet()) :: {t(), boolean()}
  def on_room_info(%__MODULE__{} = s, packet) do
    seed = Model.string(packet, "seed_name")
    new_seed = seed != s.seed_name
    s = if new_seed, do: reset(s, seed), else: s

    s = %{
      s
      | server_version: packet |> Model.obj("version") |> format_version(),
        generator_version: packet |> Model.obj("generator_version") |> format_version(),
        hint_cost: Model.int(packet, "hint_cost"),
        check_points: Model.int(packet, "location_check_points") || 1
    }

    {touch(s), new_seed}
  end

  defp format_version(nil), do: nil

  defp format_version(version) do
    "#{Model.int(version, "major") || 0}.#{Model.int(version, "minor") || 0}.#{Model.int(version, "build") || 0}"
  end

  @doc "`Connected` of the connection to `slot`: every slot, its alias, and `slot`'s own locations."
  @spec on_connected(t(), integer(), Model.packet()) :: t()
  def on_connected(%__MODULE__{} = s, slot, packet) do
    aliases = packet |> Model.array("players") |> List.wrap() |> Map.new(&{Model.int!(&1, "slot"), &1})

    slot_info = Model.obj(packet, "slot_info") || %{}
    s = Enum.reduce(slot_info, s, fn {key, value}, s -> connected_slot(s, String.to_integer(key), value, aliases) end)

    s
    |> update_player(slot, fn player ->
      %{
        player
        | checked: IdSet.new(Model.longs(packet, "checked_locations")),
          missing: IdSet.new(Model.longs(packet, "missing_locations")),
          hint_points: Model.int(packet, "hint_points")
      }
    end)
    |> touch()
  end

  defp connected_slot(s, slot, value, aliases) do
    {name, game, type} = Model.slot_fields!(value)

    cond do
      type == Model.group_type() ->
        %{s | groups: Map.put(s.groups, slot, {name, game})}

      type == Model.player_type() ->
        alias_name = aliases |> Map.get(slot, %{}) |> Model.string("alias")
        s |> add_player(slot, name, game) |> update_player(slot, &%{&1 | alias: alias_of(alias_name, &1.name)})

      true ->
        s
    end
  end

  @doc "A slot's alias (`!alias`) as the feed and the dashboard show it; its name if none is left."
  @spec alias_of(String.t() | nil, String.t()) :: String.t()
  def alias_of(nil, name), do: name
  def alias_of(alias_name, name), do: PlayerText.player_text(alias_name, @max_alias) || name

  @doc "The longest chat line the feed shows; a longer one is cut."
  @spec max_chat() :: 500
  def max_chat, do: @max_chat

  @doc "`ReceivedItems` of `slot`: from `index` 0 all of them again, else after the ones known."
  @spec on_received_items(t(), integer(), Model.packet()) :: t()
  def on_received_items(%__MODULE__{} = s, slot, packet) do
    case player(s, slot) do
      nil ->
        s

      player ->
        index = Model.int(packet, "index") || 0
        items = packet |> Model.array("items") |> List.wrap() |> Enum.map(&Model.network_item!/1)
        s |> update_player(slot, fn _p -> %{player | items: received(player.items, index, items)} end) |> touch()
    end
  end

  # A full resync from 0; after a few known, from there; missed some: appended, the next connect resyncs
  defp received(_known, 0, items), do: items

  defp received(known, index, items) do
    if index <= length(known), do: Enum.take(known, index) ++ items, else: known ++ items
  end

  @doc "What lies at `slot`'s own locations (`LocationInfo`, the answer to its scouting)."
  @spec on_location_info(t(), integer(), Model.packet()) :: t()
  def on_location_info(%__MODULE__{} = s, slot, packet) do
    items = packet |> Model.array("locations") |> List.wrap() |> Enum.map(&Model.network_item!/1)
    lock_slot = IdSet.member?(s.lock_slots, slot)

    {own, scouted} =
      Enum.reduce(items, {Map.get(s.progression_placements, slot, %{}), s.lock_scouted}, fn item, {own, scouted} ->
        {placed(own, item), if(lock_slot, do: Map.put(scouted, item.location, item), else: scouted)}
      end)

    touch(%{
      s
      | progression_placements: Map.put(s.progression_placements, slot, own),
        lock_scouted: scouted,
        scouted: IdSet.put(s.scouted, slot)
    })
  end

  defp placed(own, item) do
    if Bitwise.band(item.flags, 1) != 0,
      do: Map.put(own, item.location, item.player),
      else: Map.delete(own, item.location)
  end

  @doc "`slot` has no locations to scout."
  @spec on_nothing_to_scout(t(), integer()) :: t()
  def on_nothing_to_scout(%__MODULE__{} = s, slot), do: touch(%{s | scouted: IdSet.put(s.scouted, slot)})

  @doc "`RoomUpdate` of the connection to `slot`: its newly checked locations, its hint points, the aliases."
  @spec on_room_update(t(), integer(), Model.packet()) :: t()
  def on_room_update(%__MODULE__{} = s, slot, packet) do
    new = Model.longs(packet, "checked_locations")

    s
    |> update_player(slot, fn player ->
      player = %{player | checked: IdSet.union(player.checked, new), missing: IdSet.drop(player.missing, new)}
      hint_points(player, packet)
    end)
    |> room_aliases(Model.array(packet, "players"))
    |> touch()
  end

  defp hint_points(player, %{"hint_points" => _points} = packet),
    do: %{player | hint_points: Model.int(packet, "hint_points")}

  defp hint_points(player, _packet), do: player

  defp room_aliases(s, nil), do: s

  defp room_aliases(s, players) do
    Enum.reduce(players, s, fn %{} = p, s ->
      case Model.int(p, "slot") do
        nil -> s
        slot -> update_player(s, slot, &%{&1 | alias: alias_of(Model.string(p, "alias"), &1.name)})
      end
    end)
  end

  @doc """
  A data storage value from `Retrieved` or `SetReply`: a slot's client status, the lock slot's data (its keys and the
  worlds they open), a slot's hints. Who is connected comes from the joins and leaves the gateway hears.
  """
  @spec on_set_reply(t(), String.t(), term()) :: t()
  def on_set_reply(%__MODULE__{} = s, key, value) do
    changed =
      cond do
        String.starts_with?(key, "_read_client_status_") -> client_status(s, key, value)
        String.starts_with?(key, "_read_slot_data_") -> slot_data(s, value)
        String.starts_with?(key, "_read_hints_") -> read_hints(s, value)
        true -> s
      end

    touch(changed)
  end

  defp client_status(s, key, value) do
    slot = key |> String.split("_") |> List.last() |> String.to_integer()

    case Model.integer(value) do
      nil -> s
      status -> update_player(s, slot, &%{&1 | status: status})
    end
  end

  # Its `locks` as `Model.decode/1` reads them: in their order, as pairs
  defp slot_data(s, %{} = value) do
    case Map.get(value, "locks") do
      locks when is_list(locks) or is_map(locks) -> Enum.reduce(locks, s, &put_lock/2)
      _other -> s
    end
  end

  defp slot_data(s, _value), do: s

  # In its place where the key was there, else after the others (the slot data's order)
  defp put_lock({item, world}, s) do
    locks = List.keystore(s.locks, item, 0, {item, lock_worlds(world)})

    case world do
      %{"location_id" => id} when is_integer(id) ->
        %{s | locks: locks, key_locations: Map.put(s.key_locations, id, item)}

      _other ->
        %{s | locks: locks}
    end
  end

  defp put_lock(_entry, s), do: s

  # World Locks: the world's name; Lockageddon: the worlds and the location it hands out
  defp lock_worlds(%{} = world) do
    case Map.get(world, "slots") do
      slots when is_list(slots) -> Enum.map(slots, &(Model.text(&1) || raise(ArgumentError, "not a slot's name")))
      _other -> []
    end
  end

  defp lock_worlds(world) when is_list(world), do: []
  defp lock_worlds(world), do: [Model.text(world) || "null"]

  defp read_hints(s, hints) when is_list(hints), do: Enum.reduce(hints, s, &put_hint/2)
  defp read_hints(s, _hints), do: s

  # Every hint is sent to both players it concerns; one entry per location
  defp put_hint(%{} = h, s) do
    hint = %Hint{
      receiving_player: Model.int!(h, "receiving_player"),
      finding_player: Model.int!(h, "finding_player"),
      location: Model.int!(h, "location"),
      item: Model.int!(h, "item"),
      found: Model.bool(h, "found") || false,
      entrance: Model.string(h, "entrance") || "",
      item_flags: Model.int(h, "item_flags") || 0,
      status: Model.int(h, "status") || 0
    }

    {hints, order} = keep(s.hints, {hint.finding_player, hint.location}, hint, s.order)
    %{s | hints: hints, order: order}
  end

  defp put_hint(h, _s), do: raise(ArgumentError, "not a hint: #{inspect(h)}")

  @doc false
  # `value` at `key` of an ordered map: in its place where it was there, else after the others
  @spec keep(map(), term(), term(), integer()) :: {map(), integer()}
  def keep(entries, key, value, order) do
    case Map.fetch(entries, key) do
      {:ok, {place, _old}} -> {Map.put(entries, key, {place, value}), order}
      :error -> {Map.put(entries, key, {order + 1, value}), order + 1}
    end
  end

  @doc "The names of the games' items and locations (`DataPackage`)."
  @spec on_data_package(t(), Model.packet()) :: t()
  def on_data_package(%__MODULE__{} = s, packet) do
    data = Model.obj(packet, "data") || %{}
    games = Model.obj(data, "games") || %{}

    games
    |> Enum.reduce(s, fn {game, %{} = data}, s ->
      %{
        s
        | item_names: Map.put(s.item_names, game, names(data, "item_name_to_id")),
          location_names: Map.put(s.location_names, game, names(data, "location_name_to_id"))
      }
    end)
    |> touch()
  end

  defp names(data, key) do
    ids = Model.obj(data, key) || %{}
    Map.new(ids, fn {name, id} -> {Model.integer(id) || bad_id(id), name} end)
  end

  @spec bad_id(term()) :: no_return()
  defp bad_id(id), do: raise(ArgumentError, "not an ID: #{inspect(id)}")

  @doc """
  One of the session's events as they are kept (`id`: its place in their order, `at`: when, `kind` and its JSON
  `payload`): a packet of the game server for the feed and the slots' presence, the game server's start or end, a
  cheat's feed line, a key location handed out. One already taken (`server_cursor`) isn't taken twice; one that can't
  be taken is passed over.
  """
  @spec on_server_event(t(), integer(), integer(), String.t(), String.t()) :: t()
  def on_server_event(%__MODULE__{server_cursor: cursor} = s, id, _at, _kind, _payload) when id <= cursor, do: s

  def on_server_event(%__MODULE__{} = s, id, at, kind, payload) do
    s =
      try do
        server_event(s, at, kind, payload)
      rescue
        error ->
          Logger.warning("Passed over event #{id} (#{kind}) of seed #{s.seed_name}: #{Exception.message(error)}")
          s
      end

    touch(%{s | server_cursor: id})
  end

  defp server_event(s, at, kind, _payload) when kind in ["start", "stop"] do
    start = kind == "start"

    # A new start: whoever was connected before isn't; an end: nobody is
    s = update_players(s, &Player.go_offline(%{&1 | online: 0}, at, start))

    # A command the game server took may not have run before it went down: what it sent and the room doesn't show
    # checked is due again; a cheat's sends not come by now never come
    if start, do: %{s | handouts_sent: %{}, cheat_sends: %{}}, else: s
  end

  defp server_event(s, at, "packet", payload) do
    case Model.decode(payload) do
      {:ok, %{"cmd" => "PrintJSON"} = packet} -> Feed.on_print_json(s, packet, at)
      {:ok, %{"cmd" => "Bounced"} = packet} -> Feed.on_bounced(s, packet, at)
      _other -> s
    end
  end

  defp server_event(s, at, "handout", payload) do
    case Lines.read_handout(payload) do
      {:ok, location} -> Feed.on_handout(s, location, at)
      :error -> s
    end
  end

  defp server_event(s, at, "cheat", payload) do
    case Lines.read_cheat(payload) do
      {:ok, line} -> Feed.on_cheat(s, line, at)
      :error -> s
    end
  end

  defp server_event(s, _at, _kind, _payload), do: s

  @doc "The tracker's own connection is gone; who plays is known from the gateway's events, not from it."
  @spec on_tracker_disconnected(t()) :: t()
  def on_tracker_disconnected(%__MODULE__{} = s), do: set_connected(s, false)

  @doc "Nobody is known to be online after the connection to the server was lost."
  @spec on_connection_lost(t(), integer() | nil) :: t()
  def on_connection_lost(%__MODULE__{} = s, now \\ nil) do
    now = now || now(s)
    s |> update_players(&Player.go_offline(%{&1 | online: 0}, now, true)) |> set_connected(false)
  end
end
