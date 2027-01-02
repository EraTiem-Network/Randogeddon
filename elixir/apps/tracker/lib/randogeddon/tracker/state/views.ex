defmodule Randogeddon.Tracker.State.Views do
  @moduledoc """
  What the session's state gives the web app: the dashboard's summary with its slots, people, totals, feed lines and
  hints, a slot's details with its map, the chain of what blocks a check by names. Enums as atoms (an event's type
  `:item`, a slot's status `:not_started`, the logic that counts `:pack`/`:ours`); the blocked chain's by name
  (`"BLOCKED"`), as the core's `BlockedCheck` has them. Times in milliseconds since 1970. Written as JSON with the API's
  names by `Randogeddon.Tracker.State.ViewJson`.
  """

  defmodule ConnectionSession do
    @moduledoc """
    A stretch of time a game client was connected to a world (`ConnectionSession`; `stop` is its `end`). `implicit`:
    the tracker didn't see it join but saw it play; `cut`: ended because the tracker stopped or lost the server.
    """

    @enforce_keys [:start]
    defstruct [:start, stop: nil, implicit: false, cut: false]

    @type t :: %__MODULE__{start: integer(), stop: integer() | nil, implicit: boolean(), cut: boolean()}
  end

  defmodule FeedEvent do
    @moduledoc """
    One line of the live feed (`FeedEvent`): kept with IDs only, the `*_name` fields filled when it is shown
    (`Randogeddon.Tracker.State.Output.render/2`).
    """

    @enforce_keys [:id, :ts, :type]
    defstruct [
      :id,
      :ts,
      :type,
      slot: nil,
      sender: nil,
      receiver: nil,
      finder: nil,
      item: nil,
      location: nil,
      flags: 0,
      found: false,
      cheat: false,
      message: nil,
      cheat_action: nil,
      cheat_by: nil,
      cheat_role: nil,
      cheat_slot: nil,
      cheat_value: nil,
      cheat_count: nil,
      link: nil,
      link_source: nil,
      after_goal: nil,
      player_name: nil,
      sender_name: nil,
      receiver_name: nil,
      finder_name: nil,
      item_name: nil,
      location_name: nil
    ]

    @typedoc "`EventType`, by its serial name."
    @type type ::
            :item
            | :hint
            | :goal
            | :release
            | :collect
            | :join
            | :part
            | :chat
            | :countdown
            | :unlock
            | :handout
            | :cheat
            | :link

    @typedoc "`CheatAction`, by its serial name."
    @type cheat_action ::
            :item
            | :location
            | :release
            | :collect
            | :hint
            | :hint_location
            | :key_location
            | :key_hint
            | :unlock

    @type t :: %__MODULE__{
            id: integer(),
            ts: integer(),
            type: type(),
            slot: integer() | nil,
            sender: integer() | nil,
            receiver: integer() | nil,
            finder: integer() | nil,
            item: integer() | nil,
            location: integer() | nil,
            flags: integer(),
            found: boolean(),
            cheat: boolean(),
            message: String.t() | nil,
            cheat_action: cheat_action() | nil,
            cheat_by: String.t() | nil,
            cheat_role: String.t() | nil,
            cheat_slot: String.t() | nil,
            cheat_value: String.t() | nil,
            cheat_count: integer() | nil,
            link: String.t() | nil,
            link_source: String.t() | nil,
            after_goal: boolean() | nil,
            player_name: String.t() | nil,
            sender_name: String.t() | nil,
            receiver_name: String.t() | nil,
            finder_name: String.t() | nil,
            item_name: String.t() | nil,
            location_name: String.t() | nil
          }
  end

  defmodule LockInfo do
    @moduledoc "A world that starts locked (`LockInfo`): its key and what is known about it."

    @enforce_keys [:key, :unlocked]
    defstruct [
      :key,
      :unlocked,
      found_by: nil,
      found_at: nil,
      hinted_at: nil,
      hint_location: nil,
      hint_slot: nil,
      by_server: false
    ]

    @type t :: %__MODULE__{
            key: String.t(),
            unlocked: boolean(),
            found_by: String.t() | nil,
            found_at: integer() | nil,
            hinted_at: String.t() | nil,
            hint_location: String.t() | nil,
            hint_slot: String.t() | nil,
            by_server: boolean()
          }
  end

  defmodule HintView do
    @moduledoc "One hint (`HintView`); `slot_only`: a hint of only the slot, without its location (0, empty names)."

    @enforce_keys [:receiving_player, :finding_player, :location, :item, :found]
    defstruct [
      :receiving_player,
      :finding_player,
      :location,
      :item,
      :found,
      entrance: "",
      item_flags: 0,
      status: 0,
      finder_name: "",
      receiver_name: "",
      item_name: "",
      location_name: "",
      slot_only: false
    ]

    @type t :: %__MODULE__{
            receiving_player: integer(),
            finding_player: integer(),
            location: integer(),
            item: integer(),
            found: boolean(),
            entrance: String.t(),
            item_flags: integer(),
            status: integer(),
            finder_name: String.t(),
            receiver_name: String.t(),
            item_name: String.t(),
            location_name: String.t(),
            slot_only: boolean()
          }
  end

  defmodule HintSettings do
    @moduledoc "Which hint systems are in play (`HintSettings`); `picks`: each player's own hints at a time (0: none)."

    defstruct point_hints: true, auto_hints: true, picks: 0, cost_percent: 0, check_points: 1

    @type t :: %__MODULE__{
            point_hints: boolean(),
            auto_hints: boolean(),
            picks: non_neg_integer(),
            cost_percent: integer(),
            check_points: integer()
          }
  end

  defmodule Totals do
    @moduledoc "The session's totals (`Totals`)."

    @enforce_keys [:checked, :total, :percent, :players, :goals, :online]
    defstruct [
      :checked,
      :total,
      :percent,
      :players,
      :goals,
      :online,
      locked: 0,
      lockable: 0,
      items_sent: 0,
      progression_sent: 0,
      traps_sent: 0,
      deaths: 0,
      trap_links: 0
    ]

    @type t :: %__MODULE__{
            checked: integer(),
            total: integer(),
            percent: float(),
            players: integer(),
            goals: integer(),
            online: integer(),
            locked: integer(),
            lockable: integer(),
            items_sent: integer(),
            progression_sent: integer(),
            traps_sent: integer(),
            deaths: integer(),
            trap_links: integer()
          }
  end

  defmodule PersonSummary do
    @moduledoc "One person and their worlds (`PersonSummary`)."

    @enforce_keys [:name, :slots, :checked, :total, :percent, :goals, :online]
    defstruct [
      :name,
      :slots,
      :checked,
      :total,
      :percent,
      :goals,
      :online,
      last_activity: nil,
      play_time_ms: 0,
      user_id: nil,
      deleted: false
    ]

    @type t :: %__MODULE__{
            name: String.t(),
            slots: [integer()],
            checked: integer(),
            total: integer(),
            percent: float(),
            goals: integer(),
            online: boolean(),
            last_activity: integer() | nil,
            play_time_ms: integer(),
            user_id: String.t() | nil,
            deleted: boolean()
          }
  end

  defmodule PlayerSummary do
    @moduledoc "A world's card on the dashboard (`PlayerSummary`)."

    @enforce_keys [:slot, :name, :game, :checked, :total, :percent, :status, :online, :items_received]
    # The fields the web app reads (a map past 32 keys is a hash map: built per change)
    # credo:disable-for-next-line Credo.Check.Warning.StructFieldAmount
    defstruct [
      :slot,
      :name,
      :game,
      :checked,
      :total,
      :percent,
      :status,
      :online,
      :items_received,
      connections: 0,
      last_activity: nil,
      items_sent: 0,
      progression_sent: nil,
      progression_received: 0,
      progression_checks: nil,
      progression_checked: 0,
      sent: nil,
      available: nil,
      available_pack: nil,
      finishable: nil,
      deaths: 0,
      trap_links: 0,
      hint_points: nil,
      hint_cost: nil,
      person: nil,
      play_time_ms: 0,
      online_since: nil,
      last_online_at: nil,
      first_check_at: nil,
      goal_at: nil,
      released_at: nil,
      last_check_at: nil,
      completed_at: nil,
      lock: nil,
      logic_mismatch: nil
    ]

    @typedoc "`PlayerStatus`, by its serial name."
    @type status :: :not_started | :idle | :locked | :online | :complete | :goal | :released

    @type t :: %__MODULE__{
            slot: integer(),
            name: String.t(),
            game: String.t(),
            checked: integer(),
            total: integer(),
            percent: float(),
            status: status(),
            online: boolean(),
            items_received: integer(),
            connections: integer(),
            last_activity: integer() | nil,
            items_sent: integer(),
            progression_sent: integer() | nil,
            progression_received: integer(),
            progression_checks: integer() | nil,
            progression_checked: integer(),
            sent: integer() | nil,
            available: integer() | nil,
            available_pack: boolean() | nil,
            finishable: boolean() | nil,
            deaths: integer(),
            trap_links: integer(),
            hint_points: integer() | nil,
            hint_cost: integer() | nil,
            person: String.t() | nil,
            play_time_ms: integer(),
            online_since: integer() | nil,
            last_online_at: integer() | nil,
            first_check_at: integer() | nil,
            goal_at: integer() | nil,
            released_at: integer() | nil,
            last_check_at: integer() | nil,
            completed_at: integer() | nil,
            lock: LockInfo.t() | nil,
            logic_mismatch: String.t() | nil
          }

    @doc "Done: complete, at its goal, or released."
    @spec done?(status()) :: boolean()
    def done?(status), do: status in [:complete, :goal, :released]
  end

  defmodule Summary do
    @moduledoc """
    Everything the dashboard shows at once (`Summary`). The state fills what it knows; the live sessions (a later
    step) add the session's own (its ID, the logic, the game server's sleep, the spoiler log, the times).
    """

    alias Randogeddon.Core.Models.LogicProgress

    @enforce_keys [:title, :connected, :started_at, :version, :totals, :players, :events, :hints]
    defstruct [
      :title,
      :connected,
      :started_at,
      :version,
      :totals,
      :players,
      :events,
      :hints,
      session_id: nil,
      error: nil,
      error_refused: false,
      server_asleep: false,
      spoiler_completing: false,
      spoiler_ready: true,
      logic: nil,
      seed_name: nil,
      server_version: nil,
      generator_version: nil,
      hint_cost: nil,
      hint_settings: %HintSettings{},
      session_time_ms: 0,
      session_running_since: nil,
      finishes_at: nil,
      finished_at: nil,
      manager_unavailable: false,
      created_at: nil,
      release_mode: nil,
      people: []
    ]

    @type t :: %__MODULE__{
            title: String.t(),
            connected: boolean(),
            started_at: integer(),
            version: integer(),
            totals: Totals.t(),
            players: [PlayerSummary.t()],
            events: [FeedEvent.t()],
            hints: [HintView.t()],
            session_id: String.t() | nil,
            error: String.t() | nil,
            error_refused: boolean(),
            server_asleep: boolean(),
            spoiler_completing: boolean(),
            spoiler_ready: boolean(),
            logic: LogicProgress.t() | nil,
            seed_name: String.t() | nil,
            server_version: String.t() | nil,
            generator_version: String.t() | nil,
            hint_cost: integer() | nil,
            hint_settings: HintSettings.t(),
            session_time_ms: integer(),
            session_running_since: integer() | nil,
            finishes_at: integer() | nil,
            finished_at: integer() | nil,
            manager_unavailable: boolean(),
            created_at: integer() | nil,
            release_mode: String.t() | nil,
            people: [PersonSummary.t()]
          }
  end

  defmodule ReceivedItemView do
    @moduledoc "An item a slot received (`ReceivedItemView`): `location` empty for one from the server."

    @enforce_keys [:item, :from, :location, :flags]
    defstruct [:item, :from, :location, :flags]

    @type t :: %__MODULE__{item: String.t(), from: String.t(), location: String.t(), flags: integer()}
  end

  defmodule SentItemView do
    @moduledoc "What one of a slot's checked locations held, and whom it went to (`SentItemView`)."

    @enforce_keys [:item, :to, :location, :flags]
    defstruct [:item, :to, :location, :flags]

    @type t :: %__MODULE__{item: String.t(), to: String.t(), location: String.t(), flags: integer()}
  end

  defmodule MapRegionView do
    @moduledoc "A region of a slot's map with its locations' names (`MapRegionView`)."

    @enforce_keys [:name]
    defstruct [:name, locations: []]

    @type t :: %__MODULE__{name: String.t(), locations: [String.t()]}
  end

  defmodule MapNeedView do
    @moduledoc "An item still to come that alone opens the blocked region `region` (`MapNeedView`), by name only."

    @enforce_keys [:region, :item]
    defstruct [:region, :item]

    @type t :: %__MODULE__{region: integer(), item: String.t()}
  end

  defmodule MapView do
    @moduledoc "A slot's map (`MapView`): its regions, which connect, the ones blocked now and what opens them."

    defstruct regions: [], links: [], blocked: [], needs: []

    @type t :: %__MODULE__{
            regions: [MapRegionView.t()],
            links: [[integer()]],
            blocked: [integer()],
            needs: [MapNeedView.t()]
          }
  end

  defmodule PlayerDetail do
    @moduledoc "What one slot received and what is left in its world (`PlayerDetail`)."

    @enforce_keys [:slot, :name, :game, :items, :missing, :checked, :total]
    defstruct [
      :slot,
      :name,
      :game,
      :items,
      :missing,
      :checked,
      :total,
      progression_received: 0,
      progression_checks: nil,
      progression_checked: 0,
      sent: nil,
      available: nil,
      available_locations: [],
      available_pack: nil,
      pack_available_locations: nil,
      available_by: nil,
      available_by_changeable: false,
      finishable: nil,
      deaths: 0,
      trap_links: 0,
      sessions: [],
      hint_points: nil,
      sent_items: [],
      map: nil,
      logic_mismatch: nil
    ]

    @type t :: %__MODULE__{
            slot: integer(),
            name: String.t(),
            game: String.t(),
            items: [ReceivedItemView.t()],
            missing: [String.t()],
            checked: integer(),
            total: integer(),
            progression_received: integer(),
            progression_checks: integer() | nil,
            progression_checked: integer(),
            sent: integer() | nil,
            available: integer() | nil,
            available_locations: [String.t()],
            available_pack: boolean() | nil,
            pack_available_locations: [String.t()] | nil,
            available_by: :pack | :ours | nil,
            available_by_changeable: boolean(),
            finishable: boolean() | nil,
            deaths: integer(),
            trap_links: integer(),
            sessions: [ConnectionSession.t()],
            hint_points: integer() | nil,
            sent_items: [SentItemView.t()],
            map: MapView.t() | nil,
            logic_mismatch: String.t() | nil
          }
  end

  defmodule BlockedStep do
    @moduledoc """
    A check of the chain of what blocks a check, by names (`BlockedStep`): its slot, its name and game, its location's
    name only where the checks' names were asked for (always for the check asked about), the rest as `BlockedCheck`.
    """

    @enforce_keys [:slot, :slot_name, :game, :state]
    defstruct [
      :slot,
      :slot_name,
      :game,
      :state,
      location: nil,
      by: nil,
      needs: [],
      more: 0,
      enough: true,
      note: nil,
      ref: nil,
      again: false
    ]

    @type t :: %__MODULE__{
            slot: integer(),
            slot_name: String.t(),
            game: String.t(),
            state: String.t(),
            location: String.t() | nil,
            by: String.t() | nil,
            needs: [Randogeddon.Tracker.State.Views.BlockedNeed.t()],
            more: integer(),
            enough: boolean(),
            note: String.t() | nil,
            ref: integer() | nil,
            again: boolean()
          }
  end

  defmodule BlockedNeed do
    @moduledoc "An item a blocked check waits for, by name (`BlockedNeed`), whose it is and where its copies lie."

    @enforce_keys [:item, :player_name]
    defstruct [:item, :player_name, flags: 0, at: [], copies: 0]

    @type t :: %__MODULE__{
            item: String.t(),
            player_name: String.t(),
            flags: integer(),
            at: [BlockedStep.t()],
            copies: integer()
          }
  end

  defmodule BlockedItemStep do
    @moduledoc "Where an item of a slot still lies, by names (`BlockedItemStep`)."

    @enforce_keys [:slot, :slot_name, :game, :need]
    defstruct [:slot, :slot_name, :game, :need, placed: 0]

    @type t :: %__MODULE__{
            slot: integer(),
            slot_name: String.t(),
            game: String.t(),
            need: BlockedNeed.t(),
            placed: integer()
          }
  end

  defmodule BlockedItemNames do
    @moduledoc "The names of the items a slot can be asked about (`BlockedItemNames`)."

    @enforce_keys [:items]
    defstruct [:items]

    @type t :: %__MODULE__{items: [String.t()]}
  end

  defmodule CheatNames do
    @moduledoc """
    For the cheats (`CheatNames`): every item of the slot's game and its locations not checked yet, sorted (the state's
    part: `Randogeddon.Tracker.State.Queries.cheat_names/2`); the rest is the cheats'
    (`Randogeddon.Tracker.Cheats.Offers`): `incoming`, the open locations of other worlds that hold an item for the slot
    (`placements_known`: whether the spoiler log places anything), what a hint can name still, how many copies of each
    item the seed places for the slot, and its locations available now, or why the logic can't say.
    """

    defstruct items: [],
              locations: [],
              incoming: [],
              placements_known: false,
              hint_locations: [],
              hint_items: [],
              slot_hint_items: [],
              item_copies: %{},
              available_locations: nil,
              available_unknown: nil

    @typedoc "A location of `world`, not checked yet, that holds `item` for the slot (`IncomingCheck`)."
    @type incoming :: %{location: String.t(), world: String.t(), item: String.t()}

    @typedoc "Why the logic can't say which locations are available now (`AvailableUnknown`)."
    @type unknown :: :not_running | :no_logic | :logic_starting | :logic_stopped | :logic_failed | :not_yet

    @type t :: %__MODULE__{
            items: [String.t()],
            locations: [String.t()],
            incoming: [incoming()],
            placements_known: boolean(),
            hint_locations: [String.t()],
            hint_items: [String.t()],
            slot_hint_items: [String.t()],
            item_copies: %{optional(String.t()) => pos_integer()},
            available_locations: [String.t()] | nil,
            available_unknown: unknown() | nil
          }
  end

  defmodule AvailableNow do
    @moduledoc """
    A slot's unchecked locations available now, by their names, as each of the two logics last said: `pack` its pack's
    where that is its count (`nil`: the session's logic counts), `ours` the session's logic's (`nil`: it has no count
    for the slot), `asked`: the session's logic was asked about it.
    """

    @enforce_keys [:pack, :ours, :asked]
    defstruct [:pack, :ours, :asked]

    @type t :: %__MODULE__{pack: [String.t()] | nil, ours: [String.t()] | nil, asked: boolean()}
  end

  defmodule Handout do
    @moduledoc "A key location the tracker has the game server check: the lock slot's name and the location's ID."

    @enforce_keys [:slot_name, :location]
    defstruct [:slot_name, :location]

    @type t :: %__MODULE__{slot_name: String.t(), location: integer()}
  end
end
