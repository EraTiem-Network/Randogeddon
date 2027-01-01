defmodule Randogeddon.Tracker.Sessions.SessionAdmin do
  @moduledoc """
  The sessions' administration, but for creating one (`Randogeddon.Tracker.Sessions.Creations`) and its slots' changes
  (`Randogeddon.Tracker.Sessions.SlotChanges`): what the panel shows of the sessions someone manages (`overview/2`),
  what a new one can use (`new_session/2`), one session's own page (`view/3`), deleting it (`delete/3`), the
  auto-deletion of the finished ones (`delete_due/2`), keeping one, and letting one run without players. Deleting keeps
  the accounts: they belong to people, who will play again.

  Each takes the panel's parts first (`t:t/0`, `Randogeddon.Tracker.Web.Site.admin/1` in a request). What it answers are
  maps with the names of here; `Randogeddon.Tracker.Web.AdminJson` writes them as the API has them.
  """

  require Logger

  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.GameServerClient
  alias Randogeddon.Tracker.Sessions.GameServerLimit
  alias Randogeddon.Tracker.Sessions.IdSuggestions
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.LiveViews
  alias Randogeddon.Tracker.Sessions.PastSessions
  alias Randogeddon.Tracker.Sessions.SessionLimit
  alias Randogeddon.Tracker.Sessions.SessionLimit.Standing
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SessionPeople
  alias Randogeddon.Tracker.Sessions.SessionProblemError
  alias Randogeddon.Tracker.Sessions.Views.UserRef
  alias Randogeddon.Tracker.Sessions.WorldPlan
  alias Randogeddon.Tracker.Spoiler.Logs

  @enforce_keys [:config, :client]
  defstruct [:config, :client, sessions: LiveSessions, creations: Creations, forget_spoiler: &Logs.forget/1]

  @typedoc """
  What the administration works with: the settings, the gateway's client, the live sessions' and the creations' names;
  `forget_spoiler`: a deleted session's spoiler log is forgotten (`Randogeddon.Tracker.Spoiler.Logs.forget/2`).
  """
  @type t :: %__MODULE__{
          config: Config.t(),
          client: GameServerClient.t(),
          sessions: atom(),
          creations: GenServer.server(),
          forget_spoiler: (String.t() -> any())
        }

  @typedoc "What the panel shows of the sessions someone manages (`AdminOverview`)."
  @type overview :: %{
          sessions: [PastSessions.entry()],
          ap_versions: [String.t()],
          users: [String.t()],
          people: [UserRef.t()],
          capacity: non_neg_integer(),
          suggested_id: String.t(),
          taken: [String.t()],
          in_use: non_neg_integer(),
          left: non_neg_integer() | nil
        }

  @typedoc "What a new session can use (`NewSessionView`)."
  @type new_session :: %{
          ap_versions: [String.t()],
          suggested_id: String.t(),
          people: [UserRef.t()],
          left: non_neg_integer() | nil,
          capacity: non_neg_integer(),
          running: non_neg_integer(),
          taken: [String.t()]
        }

  @typedoc "One session as its page in the panel shows it."
  @type info :: %{
          id: String.t(),
          seed_name: String.t(),
          ap_version: String.t() | nil,
          created_at: integer() | nil,
          options: SessionOptions.t() | nil,
          worlds: [WorldPlan.t()],
          finishes_at: integer() | nil,
          finished_at: integer() | nil,
          reopen_until: integer() | nil,
          keep: boolean(),
          keep_running: boolean(),
          deletes_at: integer() | nil,
          percent: number(),
          checked: integer(),
          total: integer()
        }

  @typedoc "A session's page."
  @type view :: %{session: info(), ap_versions: [String.t()], users: [String.t()], people: [UserRef.t()]}

  # ------------------------------------------------------------------------------------------------------ showing

  @doc """
  The sessions `user` manages with their game servers (an Administrator: every session) or supports (their role says
  which: support only gets what support may do), and what a new one needs. Only Administrators get the invited accounts
  (by address) and the users' names. As the sessions were read last (every 10 s, and right after each change made
  here): the panel asks every 15 s.
  """
  @spec overview(t(), User.t()) :: overview()
  def overview(%__MODULE__{} = admin, %User{} = user) do
    taken = Creations.taken_ids(admin.creations, false)
    all = LiveSessions.all(admin.sessions)

    %{
      sessions: for(live <- all, manages?(live, user), do: entry(admin, live, user)),
      ap_versions: versions(admin.client),
      users: if(user.administrator, do: user_names(), else: []),
      people: people_for(user),
      capacity: GameServerLimit.limit(),
      suggested_id: IdSuggestions.suggest(&(&1 in taken)),
      taken: Enum.sort(taken),
      in_use: Enum.count(all, &(LiveSession.port(&1) != nil)),
      left: left(user)
    }
  end

  defp manages?(_live, %User{administrator: true}), do: true

  defp manages?(live, user),
    do: user.id in KnownSession.managers(LiveSession.known(live)) or LiveSession.role_of(live, user) == "support"

  defp entry(admin, live, user) do
    viewer = %{person: LiveSession.person_of(live, user), role: LiveSession.role_of(live, user), admin: true}
    PastSessions.entry(admin.sessions, live, admin.config.session_retention_days, viewer)
  end

  @doc """
  What a new session of `user` can use: the releases, a free ID, the accounts to pick by name, and how many more
  running sessions they may create.
  """
  @spec new_session(t(), User.t()) :: new_session()
  def new_session(%__MODULE__{} = admin, %User{} = user) do
    :ok = LiveSessions.refresh(admin.sessions)
    taken = Creations.taken_ids(admin.creations, true)

    %{
      ap_versions: versions(admin.client),
      suggested_id: IdSuggestions.suggest(&(&1 in taken)),
      people: SessionPeople.pickable(),
      left: left(user),
      capacity: GameServerLimit.limit(),
      running: running(admin.client),
      taken: Enum.sort(taken)
    }
  end

  @doc "One session as the admin panel shows it."
  @spec view(t(), String.t(), User.t()) :: view()
  def view(%__MODULE__{} = admin, id, %User{} = user) do
    live = LiveSessions.require!(admin.sessions, id)
    totals = LiveViews.shown(admin.sessions, live).summary["totals"] || %{}

    %{
      session: info(live, totals, admin.config.session_retention_days),
      ap_versions: versions(admin.client),
      users: user_names(),
      # Invited accounts (by their address) only for Administrators, as for a new session
      people: people_for(user)
    }
  end

  defp info(%LiveSession{setup: setup, finish: finish} = live, totals, days) do
    percent = totals["percent"] || 0.0

    Map.merge(PastSessions.dates(finish, percent, days), %{
      id: live.id,
      seed_name: live.record.seed_name,
      ap_version: setup && setup.ap_version,
      created_at: LiveSession.epoch_ms(live.record.created_at),
      options: options(setup),
      worlds: world_plans(live),
      finishes_at: finish && LiveSession.epoch_ms(finish.due_at),
      finished_at: finish && LiveSession.epoch_ms(finish.finished_at),
      keep: finish != nil and finish.keep,
      keep_running: setup != nil and setup.keep_running,
      percent: percent,
      checked: totals["checked"] || 0,
      total: totals["total"] || 0
    })
  end

  # Those it was created with; none for a seed set up before they were kept
  defp options(%Setup{options: text}) when is_binary(text), do: SessionOptions.kept(text)
  defp options(_none), do: nil

  @doc """
  `live`'s slots as the panel shows them: each with who plays it (or, hosted, who gets it), hosted, open to all, hosted
  here. A session from before its setup was kept: the people its archive names.
  """
  @spec world_plans(LiveSession.t()) :: [WorldPlan.t()]
  def world_plans(%LiveSession{setup: nil} = live) do
    pairs = for {person, slots} <- LiveSession.people(live), slot <- slots, do: {slot, person}
    names = Enum.group_by(pairs, fn {slot, _person} -> slot end, fn {_slot, person} -> person end)
    for slot <- pairs |> Enum.map(&elem(&1, 0)) |> Enum.uniq(), do: %WorldPlan{name: slot, users: names[slot]}
  end

  def world_plans(%LiveSession{setup: setup}) do
    ids = Map.new(setup.members, fn {id, name} -> {name, id} end)

    (Map.keys(setup.worlds) ++ Enum.to_list(setup.hosted) ++ Enum.to_list(setup.open))
    |> Enum.uniq()
    |> Enum.sort_by(&{String.downcase(&1), &1})
    |> Enum.map(&world_plan(setup, &1, ids))
  end

  defp world_plan(setup, slot, ids) do
    open = MapSet.member?(setup.open, slot)
    names = if open, do: [], else: Map.get(setup.worlds, slot, [])

    %WorldPlan{
      name: slot,
      users: names,
      user_ids: Enum.flat_map(names, &List.wrap(ids[&1])),
      hosted: MapSet.member?(setup.hosted, slot),
      direct: MapSet.member?(setup.direct, slot),
      open: open
    }
  end

  defp versions(client) do
    GameServerClient.versions(client)
  rescue
    _unavailable -> []
  end

  defp running(client) do
    client |> GameServerClient.sessions() |> Enum.count(&(&1.port != nil))
  rescue
    _unavailable -> 0
  end

  defp user_names, do: Users.active() |> Enum.map(& &1.name) |> Enum.sort()

  defp left(%User{administrator: true}), do: nil

  defp left(%User{id: id}) do
    case SessionLimit.of(id) do
      %Standing{} = standing -> Standing.left(standing)
      nil -> nil
    end
  end

  # The accounts a session can be played by; for Administrators the invited ones too (by their address)
  defp people_for(%User{administrator: false}), do: SessionPeople.pickable()

  defp people_for(_administrator) do
    Users.accounts()
    |> Enum.map(&%UserRef{id: &1.id, name: &1.name, email: if(&1.name == nil, do: &1.email)})
    |> Enum.sort_by(&String.downcase(UserRef.label(&1)))
  end

  # ----------------------------------------------------------------------------------------------------- deleting

  @doc """
  Deletes session `id` (`by`: who does): its game server stops, its files, tracker files and setup go for good; the
  logins stay. With its auto-deletion disabled (`set_keep/4`) its seed and save stay in the gateway's `old/`.
  """
  @spec delete(t(), String.t(), String.t()) :: :ok
  def delete(%__MODULE__{} = admin, id, by) do
    live = LiveSessions.require!(admin.sessions, id)
    seed = live.record.seed_name
    purge = not match?(%FinishState{keep: true}, live.finish)
    %{trackers: trackers, archives: archives} = LiveSessions.settings(admin.sessions)
    _deleted = GameServerClient.delete(admin.client, id, purge)
    :ok = clear(trackers.whereis(id))
    :ok = trackers.stop_tracker(id)
    # Its row, and with it (one statement) its setup, its events and its snapshot: its ID may be a new session's later,
    # nothing of this one is left to be heard then
    _gone = SessionSetup.delete(seed)
    :ok = Archives.delete(archives, id)
    _ = admin.forget_spoiler.(id)
    :ok = LiveSessions.refresh(admin.sessions)
    Logger.info("#{by} deleted session #{id} (seed #{seed})#{if purge, do: " for good"}")
  end

  defp clear(nil), do: :ok

  defp clear(tracker) do
    TrackerService.clear(tracker)
  catch
    :exit, _gone -> :ok
  end

  @doc """
  Deletes the finished sessions whose time has come by `now` (`SESSION_RETENTION_DAYS` after they finished, or after
  their auto-deletion was enabled again), unless their auto-deletion is disabled. One that fails doesn't keep the
  others.
  """
  @spec delete_due(t(), DateTime.t()) :: :ok
  def delete_due(%__MODULE__{} = admin, now) do
    now = DateTime.to_naive(now)

    admin.sessions
    |> LiveSessions.all()
    |> Enum.filter(&due?(&1.finish, admin.config.session_retention_days, now))
    |> Enum.each(&delete_old(admin, &1.id))
  end

  defp due?(%FinishState{finished_at: %NaiveDateTime{} = at} = finish, days, now) do
    case PastSessions.deletes_at(at, finish.keep, days, finish.retained_since) do
      nil -> false
      due -> NaiveDateTime.after?(now, due)
    end
  end

  defp due?(_running, _days, _now), do: false

  defp delete_old(admin, id) do
    delete(admin, id, "auto-deletion")
  rescue
    problem -> Logger.warning("Could not delete the old session #{id}: #{Exception.message(problem)}")
  catch
    :exit, reason -> Logger.warning("Could not delete the old session #{id}: #{inspect(reason)}")
  end

  # ------------------------------------------------------------------------------------------------ its switches

  @doc "`keep` disables session `id`'s auto-deletion; deleting it by hand stays possible."
  @spec set_keep(t(), String.t(), boolean(), String.t()) :: :ok
  def set_keep(%__MODULE__{} = admin, id, keep, by) do
    live = LiveSessions.require!(admin.sessions, id)
    :ok = there!(SessionFinish.set_keep(live.record.seed_name, keep), id)
    :ok = LiveSessions.refresh(admin.sessions)
    Logger.info("#{by} #{if keep, do: "disabled", else: "enabled"} the auto-deletion of #{id}")
  end

  @doc "`keep`: session `id`'s game server keeps running without players; else it sleeps when idle."
  @spec set_keep_running(t(), String.t(), boolean(), String.t()) :: :ok
  def set_keep_running(%__MODULE__{} = admin, id, keep, by) do
    live = LiveSessions.require!(admin.sessions, id)
    :ok = there!(SessionSetup.set_keep_running(live.record.seed_name, keep), id)
    :ok = LiveSessions.refresh(admin.sessions)
    Logger.info("#{by} let #{id} #{if keep, do: "keep running without players", else: "sleep when idle"}")
  end

  @doc "How many own hints each player of session `id` has open at a time; only where it was made with them."
  @spec set_hint_picks(t(), String.t(), integer(), String.t()) :: :ok
  def set_hint_picks(%__MODULE__{} = admin, id, count, by) do
    live = LiveSessions.require!(admin.sessions, id)
    if LiveSession.finished?(live), do: SessionProblemError.raise!(409, :session_finished)
    if LiveSession.options(live).hint_picks == 0, do: SessionProblemError.raise!(409, :no_own_hints)
    if count < 1, do: SessionProblemError.raise!(400, :not_possible)
    change = &(&1 |> SessionOptions.kept() |> SessionOptions.with_hint_picks(count) |> SessionOptions.to_json())
    :ok = there!(SessionSetup.change_options(live.record.seed_name, change), id)
    :ok = LiveSessions.refresh(admin.sessions)
    Logger.info("#{by} set the players' own hints of #{id} to #{count} at a time")
  end

  defp there!(true, _id), do: :ok
  defp there!(false, id), do: SessionProblemError.no_session!(id)
end
