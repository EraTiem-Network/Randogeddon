defmodule Randogeddon.Tracker.Sessions.LiveSession do
  @moduledoc """
  One session as the live sessions know it: its row, its setup, its session time and finish state (each as the last read
  of every session found them), its game server as the gateway reported it at its last look (`nil`: the gateway has
  none, or couldn't be asked) and the people its archive names. Kept in the live sessions' table
  (`Randogeddon.Tracker.Sessions.LiveSessions`), which everyone reads a copy from: so only what is small is in it, what
  was kept of its dashboard is `LiveSessions.kept/2`'s. Its tracker runs under `Randogeddon.Tracker.Live.Trackers` while
  it isn't finished.

  What is worked out of it alone: whether it is finished, asleep, its spoiler log's state, a Session-Manager kept
  out, its options, who plays what (`KnownSession`'s rules, `known/1`), who may read the logic's reasons and choose a
  slot's available checks.
  """

  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Core.Stores.SessionSetup.RoleEntry
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.SessionTime.RunTime
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Accounts.UserNames
  alias Randogeddon.Tracker.Sessions.KnownSession

  @enforce_keys [:id, :record]
  defstruct [:id, :record, setup: nil, time: nil, finish: nil, server: nil, archived_people: []]

  @type t :: %__MODULE__{
          id: String.t(),
          record: SessionRecord.t(),
          setup: Setup.t() | nil,
          time: RunTime.t() | nil,
          finish: FinishState.t() | nil,
          server: map() | nil,
          archived_people: KnownSession.people()
        }

  @typedoc "The options it was created with that the summary shows (SessionOptions' defaults for a seed from before)."
  @type options :: %{
          point_hints: boolean(),
          auto_hints: boolean(),
          hint_picks: non_neg_integer(),
          release_mode: String.t()
        }

  @default_options %{point_hints: true, auto_hints: true, hint_picks: 0, release_mode: "auto"}

  @doc "It as the login and the people's routes know a session (`KnownSession`)."
  @spec known(t()) :: KnownSession.t()
  def known(%__MODULE__{} = live) do
    %KnownSession{id: live.id, record: live.record, setup: live.setup, archived_people: live.archived_people}
  end

  @doc "It is finished."
  @spec finished?(t()) :: boolean()
  def finished?(%__MODULE__{finish: %FinishState{finished_at: at}}), do: at != nil
  def finished?(%__MODULE__{}), do: false

  @doc "Its game server sleeps (nobody played for a while): no connection to it, and that's no problem."
  @spec asleep?(t()) :: boolean()
  def asleep?(%__MODULE__{server: %{state: %{status: :idle}}}), do: true
  def asleep?(%__MODULE__{}), do: false

  @doc """
  Its spoiler log has its playthrough (completed after the seed): also when completing it stopped, or the gateway
  hasn't said.
  """
  @spec playthrough_ready?(t()) :: boolean()
  def playthrough_ready?(%__MODULE__{server: %{spoiler: %SpoilerProgress{} = spoiler}}),
    do: spoiler.level >= 2 or spoiler.stopped != nil

  def playthrough_ready?(%__MODULE__{}), do: true

  @doc "Its spoiler log is being completed after the seed (and nothing stopped that)."
  @spec spoiler_completing?(t()) :: boolean()
  def spoiler_completing?(%__MODULE__{server: %{spoiler: %SpoilerProgress{stopped: stopped}}}), do: stopped == nil
  def spoiler_completing?(%__MODULE__{}), do: false

  @doc "Its logic, as the gateway said at its last look; `nil`: none."
  @spec logic(t()) :: map() | nil
  def logic(%__MODULE__{server: %{logic: logic}}), do: logic
  def logic(%__MODULE__{}), do: nil

  @doc "Where its game server runs (its port on the gateway's host); `nil`: none runs."
  @spec port(t()) :: integer() | nil
  def port(%__MODULE__{server: %{port: port}}), do: port
  def port(%__MODULE__{}), do: nil

  @doc "The room password of its game server's current start; `nil`: none."
  @spec room_password(t()) :: String.t() | nil
  def room_password(%__MODULE__{server: %{room_password: password}}), do: password
  def room_password(%__MODULE__{}), do: nil

  @doc "A Session-Manager of it can't act for it now (kept out by an Administrator, or gone), while it runs."
  @spec manager_unavailable?(t(), DateTime.t()) :: boolean()
  def manager_unavailable?(live, now \\ DateTime.utc_now())

  def manager_unavailable?(%__MODULE__{setup: %Setup{roles: roles}} = live, now) do
    not finished?(live) and Enum.any?(roles, fn {_id, entry} -> unavailable_manager?(entry, now) end)
  end

  def manager_unavailable?(%__MODULE__{}, _now), do: false

  defp unavailable_manager?(%RoleEntry{role: "manager"} = entry, now), do: RoleEntry.unavailable?(entry, now)
  defp unavailable_manager?(_entry, _now), do: false

  @doc "The options it was created with; the defaults for a seed from before (or options that don't read)."
  @spec options(t()) :: options()
  def options(%__MODULE__{setup: %Setup{options: text}}) when is_binary(text) do
    case JSON.decode(text) do
      {:ok, %{} = object} -> options_of(object)
      _other -> @default_options
    end
  end

  def options(%__MODULE__{}), do: @default_options

  defp options_of(object) do
    %{
      point_hints: flag(object, "pointHints"),
      auto_hints: flag(object, "autoHints"),
      hint_picks: if(is_integer(object["hintPicks"]), do: object["hintPicks"], else: 0),
      release_mode: mode(object)
    }
  end

  defp flag(object, key), do: if(is_boolean(object[key]), do: object[key], else: true)
  defp mode(object), do: if(is_binary(object["releaseMode"]), do: object["releaseMode"], else: "auto")

  @doc "Who plays which of its slots (`KnownSession.people/1`)."
  @spec people(t()) :: KnownSession.people()
  def people(%__MODULE__{} = live), do: KnownSession.people(known(live))

  @doc "`user`'s part in it, by its code (`KnownSession.role_of/2`)."
  @spec role_of(t(), User.t()) :: String.t() | nil
  def role_of(%__MODULE__{} = live, %User{} = user), do: KnownSession.role_of(known(live), user)

  @doc "Who `user` is in it: the name they play it by (`KnownSession.person_of/2`)."
  @spec person_of(t(), User.t()) :: String.t() | nil
  def person_of(%__MODULE__{} = live, %User{} = user), do: KnownSession.person_of(known(live), user)

  @doc "Its slots open to all of its players that aren't hosted: every player of it plays them."
  @spec open_slots(t()) :: [String.t()]
  def open_slots(%__MODULE__{setup: %Setup{open: open, hosted: hosted}}),
    do: open |> MapSet.difference(hosted) |> Enum.sort_by(&String.downcase/1)

  def open_slots(%__MODULE__{}), do: []

  @doc "The slots `person` plays: their own and the ones open to all; not the hosted ones."
  @spec played_by(t(), String.t() | nil) :: [String.t()]
  def played_by(%__MODULE__{} = live, person) do
    if person in [nil, UserNames.hosted(), UserNames.everyone()],
      do: [],
      else: KnownSession.slots_of(people(live), person) ++ open_slots(live)
  end

  @doc "The hosted slots `person` gets: the open ones, and the ones naming them."
  @spec hosted_for(t(), String.t() | nil) :: [String.t()]
  def hosted_for(%__MODULE__{setup: %Setup{} = setup}, person) when is_binary(person) do
    setup.hosted
    |> Enum.filter(&(MapSet.member?(setup.open, &1) or person in Map.get(setup.worlds, &1, [])))
    |> Enum.sort_by(&String.downcase/1)
  end

  def hosted_for(%__MODULE__{}, _person), do: []

  @doc "Whether `user` runs it: an Administrator (as their login acts) or one of its Session-Managers."
  @spec managed_by?(t(), User.t()) :: boolean()
  def managed_by?(%__MODULE__{} = live, %User{} = user), do: user.administrator or role_of(live, user) == "manager"

  @doc """
  Whether `user` reads why a slot's logic doesn't fit: an Administrator (as their login acts), its Session-Managers and
  its support.
  """
  @spec reads_logic_reasons?(t(), User.t()) :: boolean()
  def reads_logic_reasons?(%__MODULE__{} = live, %User{} = user),
    do: user.administrator or role_of(live, user) in ["manager", "support"]

  @doc """
  Whether `user` chooses which logic counts the available checks of its slot `slot_name`: an Administrator, its
  Session-Managers, and who plays it.
  """
  @spec chooses_available_by?(t(), User.t(), String.t()) :: boolean()
  def chooses_available_by?(%__MODULE__{} = live, %User{} = user, slot_name) do
    user.administrator or role_of(live, user) == "manager" or slot_name in played_by(live, person_of(live, user))
  end

  @doc "A time of the database (UTC) as epoch milliseconds; `nil` stays."
  @spec epoch_ms(NaiveDateTime.t() | nil) :: integer() | nil
  def epoch_ms(nil), do: nil
  def epoch_ms(%NaiveDateTime{} = time), do: time |> DateTime.from_naive!("Etc/UTC") |> DateTime.to_unix(:millisecond)

  @doc "The session's own fields of its summary (what the state doesn't know), as `Summary`'s JSON names them."
  @spec summary_fields(t()) :: map()
  def summary_fields(%__MODULE__{} = live) do
    %{
      "sessionId" => live.id,
      "spoilerCompleting" => spoiler_completing?(live),
      "spoilerReady" => playthrough_ready?(live),
      "sessionTimeMs" => (live.time && live.time.run_time_ms) || 0,
      "sessionRunningSince" => live.time && epoch_ms(live.time.counted_until),
      "finishesAt" => live.finish && epoch_ms(live.finish.due_at),
      "finishedAt" => live.finish && epoch_ms(live.finish.finished_at),
      "managerUnavailable" => manager_unavailable?(live),
      "createdAt" => epoch_ms(live.record.created_at),
      "releaseMode" => options(live).release_mode
    }
  end
end
