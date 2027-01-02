defmodule Randogeddon.Core.Stores.SessionSetup do
  @moduledoc """
  The sessions as the admin panel sets them up. The gateway reads `launch_of/1` and `idle_rules/1`, from `sessions` and
  `session_hosted_slots` alone: its role reads nothing of the accounts. The rest is the tracker's: a session created
  with its worlds, hosted and open slots, its slots' players changed, a slot hosted or direct, kept running, the
  sessions each account created, a session's setup (`of/1`, `all/0`) and its deletion.

  The accounts' and the sessions' IDs are text (`xxxxxxxx-…`); the times UTC without a zone (`NaiveDateTime`), a
  `DateTime` given is taken in UTC.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.AccountRows
  alias Randogeddon.Core.Stores.SessionRows
  alias Randogeddon.Core.Stores.Users.Block

  defmodule IdleRules do
    @moduledoc """
    Whether a session's game server may sleep without players (`keep_running`), its hosted slots (they don't count as
    players) and of them the `direct` ones, whose Minecraft server the gateway runs.
    """

    @enforce_keys [:keep_running, :hosted]
    defstruct [:keep_running, :hosted, direct: MapSet.new()]

    @type t :: %__MODULE__{keep_running: boolean(), hosted: MapSet.t(String.t()), direct: MapSet.t(String.t())}
  end

  defmodule RoleEntry do
    @moduledoc """
    Someone's role in a session besides playing: `manager`, `support` or `watcher`, with their name in it; whether their
    account is deleted, and an Administrator keeping them out.
    """

    alias Randogeddon.Core.Stores.Users.Block

    @enforce_keys [:role, :name]
    defstruct [:role, :name, deleted: false, block: nil]

    @type t :: %__MODULE__{role: String.t(), name: String.t(), deleted: boolean(), block: Block.t() | nil}

    @doc "They can't act for the session at `now`: their account is gone, or an Administrator keeps it out."
    @spec unavailable?(t(), DateTime.t()) :: boolean()
    def unavailable?(%__MODULE__{} = entry, now \\ DateTime.utc_now()) do
      entry.deleted or (entry.block != nil and Block.holds?(entry.block, now))
    end
  end

  defmodule Setup do
    @moduledoc """
    A session as the admin panel set it up: the Archipelago version, the options (JSON), and which users play which
    world (`worlds`: slot name => the names they have in this session, by name; `members`: user ID => that name;
    `deleted`: the members whose account is deleted; `roles`: who else has a role in it; `avatars`: user ID => the hash
    of their avatar, for all of these who have one). Its `hosted` slots (games that run as a server of their own, played
    by no account), of them the `direct` ones (whose Minecraft server Randogeddon runs itself); its `open` slots (played
    by every one of its players, or for a hosted one theirs to join); who created it (`created_by`: it counts towards
    their limit while it runs); whether its game server keeps running without players (`keep_running`). Each slot's
    names come by name; the slots themselves are in no order (sort them where they are shown: by name without regard to
    case, then as they are).
    """

    alias Randogeddon.Core.Stores.SessionSetup.RoleEntry

    @enforce_keys [:seed_name, :ap_version, :options, :created_at, :worlds]
    defstruct [
      :seed_name,
      :ap_version,
      :options,
      :created_at,
      :worlds,
      members: %{},
      deleted: MapSet.new(),
      avatars: %{},
      roles: %{},
      hosted: MapSet.new(),
      created_by: nil,
      keep_running: false,
      direct: MapSet.new(),
      open: MapSet.new()
    ]

    @type t :: %__MODULE__{
            seed_name: String.t(),
            ap_version: String.t() | nil,
            options: String.t() | nil,
            created_at: NaiveDateTime.t(),
            worlds: %{optional(String.t()) => [String.t()]},
            members: %{optional(String.t()) => String.t()},
            deleted: MapSet.t(String.t()),
            avatars: %{optional(String.t()) => String.t()},
            roles: %{optional(String.t()) => RoleEntry.t()},
            hosted: MapSet.t(String.t()),
            created_by: String.t() | nil,
            keep_running: boolean(),
            direct: MapSet.t(String.t()),
            open: MapSet.t(String.t())
          }
  end

  @typedoc "Slot name => the accounts (IDs) who play it."
  @type worlds :: %{optional(String.t()) => [String.t()]} | [{String.t(), [String.t()]}]

  @sessions "SELECT id, seed_name, ap_version, options, created_at, created_by, keep_running FROM sessions"
  @world_rows "SELECT w.session_id, w.slot_name, w.user_id, w.user_name, u.name, u.deleted_at, a.hash " <>
                "FROM session_worlds w JOIN users u ON u.id = w.user_id LEFT JOIN avatars a ON a.user_id = w.user_id"
  @role_rows "SELECT r.session_id, r.user_id, r.role, r.user_name, u.name, u.deleted_at, u.blocked_at, " <>
               "u.blocked_until, a.hash FROM session_roles r JOIN users u ON u.id = r.user_id " <>
               "LEFT JOIN avatars a ON a.user_id = r.user_id"
  @insert_world "INSERT INTO session_worlds (session_id, slot_name, user_id, user_name) VALUES ($1, $2, $3, $4)"
  @insert_hosted "INSERT INTO session_hosted_slots (session_id, slot_name, direct) VALUES ($1, $2, $3)"
  @insert_open "INSERT INTO session_open_slots (session_id, slot_name) VALUES ($1, $2)"
  @take_over "UPDATE sessions SET public_id = $2, ap_version = $3, options = $4, created_by = $5 WHERE id = $1"
  @running "finished_at IS NULL AND created_by IS NOT NULL"

  @doc """
  What `seed_name`'s game server starts with: its Archipelago version and its options (JSON), each `nil` when not set;
  `nil`: no such session.
  """
  @spec launch_of(String.t()) :: {String.t() | nil, String.t() | nil} | nil
  def launch_of(seed_name) do
    Database.transaction(fn ->
      case Database.rows("SELECT ap_version, options FROM sessions WHERE seed_name = $1", [seed_name]) do
        [[version, options]] -> {version, options}
        [] -> nil
      end
    end)
  end

  @doc "Whether `seed_name`'s game server may sleep without players, and its hosted slots; `nil`: no such session."
  @spec idle_rules(String.t()) :: IdleRules.t() | nil
  def idle_rules(seed_name) do
    Database.transaction(fn ->
      case Database.rows("SELECT id, keep_running FROM sessions WHERE seed_name = $1", [seed_name]) do
        [[id, keep_running]] ->
          slots = Database.rows("SELECT slot_name, direct FROM session_hosted_slots WHERE session_id = $1", [id])

          %IdleRules{
            keep_running: keep_running,
            hosted: MapSet.new(slots, fn [slot, _direct] -> slot end),
            direct: slots |> Enum.filter(fn [_slot, direct] -> direct end) |> MapSet.new(fn [slot, _direct] -> slot end)
          }

        [] ->
          nil
      end
    end)
  end

  @doc """
  Records `seed_name`'s session as `public_id` with its Archipelago version and options (JSON); `worlds`: slot name =>
  the accounts who play it. Options: `now:` when it is created, `hosted:` its hosted slots, of them `direct:` the ones
  whose Minecraft server Randogeddon runs, `open:` its slots open to all of its players, `created_by:` its creator's
  account. `false`: the seed is another session's already (set up in the panel), which stays as it is; only the bare
  row of a seed from before Phase 4 (the host's CLI) is taken over. An ID that is another session's is refused by the
  database (`Randogeddon.Core.DatabaseError`).
  """
  @spec create(String.t(), String.t(), String.t(), String.t(), worlds(), keyword()) :: boolean()
  def create(public_id, seed_name, ap_version, options, worlds, settings \\ []) do
    now = settings |> Keyword.get(:now, DateTime.utc_now()) |> SessionRows.stored()
    launch = [public_id, ap_version, options, settings[:created_by] && AccountRows.raw(settings[:created_by])]

    Database.transaction(fn ->
      case Database.rows("SELECT id, options FROM sessions WHERE seed_name = $1 FOR UPDATE", [seed_name]) do
        [[_key, options]] when options != nil -> false
        [[key, nil]] -> set_up(key, launch, worlds, settings)
        # Two creations of a new seed at once: the seed's unique index refuses the second, whose next try finds it
        [] -> seed_name |> SessionRows.insert(now, public_id) |> set_up(launch, worlds, settings)
      end
    end)
  end

  defp set_up(key, launch, worlds, settings) do
    direct = settings |> Keyword.get(:direct, []) |> MapSet.new()
    _ = Database.rows(@take_over, [key | launch])
    :ok = add_worlds(key, worlds)
    hosted = Keyword.get(settings, :hosted, [])
    Enum.each(hosted, fn slot -> Database.rows(@insert_hosted, [key, slot, MapSet.member?(direct, slot)]) end)
    Enum.each(Keyword.get(settings, :open, []), fn slot -> Database.rows(@insert_open, [key, slot]) end)
    true
  end

  defp add_worlds(key, worlds) do
    pairs = for {slot, users} <- worlds, user <- Enum.uniq(users), do: {slot, user}
    names = pairs |> Enum.map(fn {_slot, user} -> user end) |> Enum.uniq() |> names()

    Enum.each(pairs, fn {slot, user} ->
      Database.rows(@insert_world, [key, slot, AccountRows.raw(user), names[user]])
    end)
  end

  # What `users` are called in a new session: their name, or for an invited user the name the admin suggested (or
  # `SessionRows.invited_name/2`: never anything of their address, which only Administrators see) until they sign up
  defp names([]), do: %{}

  defp names(users) do
    raw = Enum.map(users, &AccountRows.raw/1)

    suggested =
      "SELECT user_id, suggested_name FROM invitations WHERE user_id = ANY($1)"
      |> Database.rows([raw])
      |> Map.new(fn [id, name] -> {AccountRows.id(id), name} end)

    "SELECT id, name FROM users WHERE id = ANY($1)"
    |> Database.rows([raw])
    |> Map.new(fn [raw_id, name] ->
      id = AccountRows.id(raw_id)
      {id, name || SessionRows.invited_name(id, suggested[id])}
    end)
  end

  @doc """
  Who plays `seed_name`'s slot `slot` now (or, hosted, gets it): exactly `users`, or every player of the session
  (`open`, nobody named); `false`: no such session.
  """
  @spec set_slot_players(String.t(), String.t(), [String.t()], boolean()) :: boolean()
  def set_slot_players(seed_name, slot, users, open) do
    in_session(seed_name, fn key ->
      _ = Database.rows("DELETE FROM session_worlds WHERE session_id = $1 AND slot_name = $2", [key, slot])
      :ok = add_worlds(key, [{slot, if(open, do: [], else: users)}])
      _ = Database.rows("DELETE FROM session_open_slots WHERE session_id = $1 AND slot_name = $2", [key, slot])
      _ = if open, do: Database.rows(@insert_open, [key, slot])
      true
    end)
  end

  @doc """
  Makes `seed_name`'s slot `slot` hosted (its game runs as a server of its own), or no longer: then its direct switch
  goes with it. `false`: no such session.
  """
  @spec set_hosted(String.t(), String.t(), boolean()) :: boolean()
  def set_hosted(seed_name, slot, hosted) do
    in_session(seed_name, fn key ->
      _ = Database.rows("DELETE FROM session_hosted_slots WHERE session_id = $1 AND slot_name = $2", [key, slot])
      _ = if hosted, do: Database.rows(@insert_hosted, [key, slot, false])
      true
    end)
  end

  @doc "Lets Randogeddon run `seed_name`'s hosted slot `slot`'s Minecraft server itself, or not; `false`: no such slot."
  @spec set_direct(String.t(), String.t(), boolean()) :: boolean()
  def set_direct(seed_name, slot, direct) do
    statement = "UPDATE session_hosted_slots SET direct = $3 WHERE session_id = $1 AND slot_name = $2"
    in_session(seed_name, fn key -> AccountRows.count(statement, [key, slot, direct]) > 0 end)
  end

  @doc "Lets `seed_name`'s game server keep running without players, or sleep when idle; `false`: no such session."
  @spec set_keep_running(String.t(), boolean()) :: boolean()
  def set_keep_running(seed_name, keep) do
    statement = "UPDATE sessions SET keep_running = $2 WHERE seed_name = $1"
    Database.transaction(fn -> AccountRows.count(statement, [seed_name, keep]) > 0 end)
  end

  @doc "What `change` makes of `seed_name`'s options (JSON, `nil`: none); `false`: no such session."
  @spec change_options(String.t(), (String.t() | nil -> String.t())) :: boolean()
  def change_options(seed_name, change) do
    Database.transaction(fn ->
      case Database.rows("SELECT options FROM sessions WHERE seed_name = $1 FOR UPDATE", [seed_name]) do
        [[options]] ->
          values = [seed_name, change.(options)]
          AccountRows.count("UPDATE sessions SET options = $2 WHERE seed_name = $1", values) > 0

        [] ->
          false
      end
    end)
  end

  defp in_session(seed_name, work) do
    Database.transaction(fn ->
      case SessionRows.key_of_seed(seed_name) do
        nil -> false
        key -> work.(key)
      end
    end)
  end

  @doc "How many sessions that aren't finished each account created (for the limit per user); none: not in it."
  @spec running_created() :: %{optional(String.t()) => pos_integer()}
  def running_created do
    Database.transaction(fn ->
      "SELECT created_by, count(*) FROM sessions WHERE #{@running} GROUP BY created_by"
      |> Database.rows()
      |> Map.new(fn [id, count] -> {AccountRows.id(id), count} end)
    end)
  end

  @doc "How many sessions that aren't finished `user_id` created."
  @spec running_created_by(String.t()) :: non_neg_integer()
  def running_created_by(user_id) do
    statement = "SELECT count(*) FROM sessions WHERE finished_at IS NULL AND created_by = $1"

    Database.transaction(fn ->
      [[count]] = Database.rows(statement, [AccountRows.raw(user_id)])
      count
    end)
  end

  @doc "`seed_name`'s setup; `nil`: no such session."
  @spec of(String.t()) :: Setup.t() | nil
  def of(seed_name) do
    Database.transaction(fn ->
      case Database.rows("#{@sessions} WHERE seed_name = $1", [seed_name]) do
        [[key | _rest] = row] -> setups([row], key)[seed_name]
        [] -> nil
      end
    end)
  end

  @doc """
  Every session's setup, by its seed's name: each table read once for all of them, each setup as `of/1` gives it.
  """
  @spec all() :: %{optional(String.t()) => Setup.t()}
  def all, do: Database.transaction(fn -> @sessions |> Database.rows() |> of_rows() end)

  @doc """
  The setups of every session from its columns id, seed_name, ap_version, options, created_at, created_by and
  keep_running (`rows`), by its seed's name; inside the transaction it is called in.
  """
  @spec of_rows([[term()]]) :: %{optional(String.t()) => Setup.t()}
  def of_rows(rows), do: setups(rows, nil)

  # The setups of the sessions `rows`; `only`: their one session's key, `nil`: they are every session
  defp setups(rows, only) do
    worlds = only |> of_these(@world_rows, "w") |> Enum.group_by(&hd/1, &tl/1)
    roles = only |> of_these(@role_rows, "r") |> Enum.group_by(&hd/1, &tl/1)
    hosted = only |> of_these("SELECT session_id, slot_name, direct FROM session_hosted_slots", nil)
    open = only |> of_these("SELECT session_id, slot_name FROM session_open_slots", nil)
    hosted = Enum.group_by(hosted, &hd/1, &tl/1)
    open = Enum.group_by(open, &hd/1, fn [_key, slot] -> slot end)

    Map.new(rows, fn [key, seed | _rest] = row ->
      {seed, setup(row, Map.get(worlds, key, []), Map.get(roles, key, []), Map.get(hosted, key, []), open[key])}
    end)
  end

  # A table's rows of that one session, or of every session
  defp of_these(nil, statement, _alias), do: Database.rows(statement)
  defp of_these(key, statement, nil), do: Database.rows(statement <> " WHERE session_id = $1", [key])
  defp of_these(key, statement, name), do: Database.rows("#{statement} WHERE #{name}.session_id = $1", [key])

  defp setup([_key, seed, ap_version, options, created_at, created_by, keep_running], worlds, roles, hosted, open) do
    # The database gives the rows in no order of its own: by slot, then by player
    worlds = Enum.sort_by(worlds, &order/1)
    members = Enum.map(worlds, fn [_slot | member] -> member end)

    %Setup{
      seed_name: seed,
      ap_version: ap_version,
      options: options,
      created_at: created_at,
      worlds: Enum.group_by(worlds, &hd/1, &world_name/1),
      members: Map.new(worlds, fn [_slot, id | _rest] = row -> {AccountRows.id(id), world_name(row)} end),
      deleted:
        for([_slot, raw, _then, _now, at, _avatar] <- worlds, at != nil, into: MapSet.new(), do: AccountRows.id(raw)),
      avatars: for([raw | row] <- members ++ roles, hash = List.last(row), into: %{}, do: {AccountRows.id(raw), hash}),
      roles: Map.new(roles, &role/1),
      hosted: MapSet.new(hosted, fn [slot, _direct] -> slot end),
      created_by: created_by && AccountRows.id(created_by),
      keep_running: keep_running,
      direct: for([slot, true] <- hosted, into: MapSet.new(), do: slot),
      open: MapSet.new(open || [])
    }
  end

  defp order([slot | _rest] = row), do: {String.downcase(slot), slot, row |> world_name() |> String.downcase()}

  # The name of then; rows from before V7 without one: the current name, else the ID's start
  defp world_name([_slot, id, then, now, _deleted, _avatar]), do: then || now || String.slice(AccountRows.id(id), 0, 8)

  defp role([raw, role, then, now, deleted_at, blocked_at, blocked_until, _avatar]) do
    id = AccountRows.id(raw)

    block =
      blocked_at &&
        %Block{at: SessionRows.utc(blocked_at), until: SessionRows.utc(blocked_until), reason: nil, by: nil}

    {id, %RoleEntry{role: role, name: then || now || String.slice(id, 0, 8), deleted: deleted_at != nil, block: block}}
  end

  @doc """
  Removes the session with its slot passwords, world assignments, session time, events and snapshot (one statement:
  the foreign keys take them along); the users stay. `false`: no such session.
  """
  @spec delete(String.t()) :: boolean()
  def delete(seed_name) do
    Database.transaction(fn -> AccountRows.count("DELETE FROM sessions WHERE seed_name = $1", [seed_name]) > 0 end)
  end
end
