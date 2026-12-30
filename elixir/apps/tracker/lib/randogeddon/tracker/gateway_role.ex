defmodule Randogeddon.Tracker.GatewayRole do
  @moduledoc """
  The gateway's own database role. The gateway runs Archipelago's Python next to itself (the generator, the game
  servers, the apworlds); in its image as another user, which can't read the gateway's database login, but should one
  get it, its role gets only what the gateway needs: reading the sessions, their hosted slots, the slot passwords and
  the settings that apply to everyone, counting a session's time, and adding what it hears on the game servers
  (`session_events`, of the kinds the gateway writes only; its four columns, never an ID of its own), and what
  it holds: the sessions' files (`session_files`) and the uploaded APWorlds and tracker packs (`library_files`,
  `prepared_packs`). Nothing of the accounts (password
  hashes, addresses, logins, two-factor secrets), no other writes, and at most 6 connections at once.

  Made, or brought back to exactly its rights, by the tracker at each start after the migrations (`ensure/2`); taken
  back when no password for it is set any more (`retire/1`). Only what differs is changed: the policy needs the table to
  itself for a moment, which a running dump would make everyone wait for.
  """

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Repo

  # Its pool has 3 (the gateway opens no other); as many again are room for a restart, whose old connections may linger
  # a moment. Temporary tables it can't make either: the compose service database-roles takes that right from everyone
  # but the superuser (only the database's owner can)
  @connection_limit 6

  # The kinds of session_events the gateway writes; the others (a `cheat`) are the tracker's. The policy on the table
  # (row-level security, V28) that lets the role add them
  @event_kinds ["packet", "start", "stop"]
  @event_policy "gateway_event_kinds"

  # What the role reads whole, and what it may write column by column
  @reads ["sessions", "session_hosted_slots", "slot_passwords", "app_settings"]
  # What it holds itself: the sessions' files, the APWorlds and tracker packs
  @holds [
    "session_files",
    "session_file_parts",
    "library_files",
    "library_file_parts",
    "prepared_packs",
    "prepared_pack_parts"
  ]
  @holding ["SELECT", "INSERT", "UPDATE", "DELETE"]
  @updates [{"sessions", ["run_time_ms", "counted_until"]}]
  @inserts [{"session_events", ["session", "at_ms", "kind", "packet"]}]

  @table_rights MapSet.new(
                  Enum.map(@reads, &"#{&1}:SELECT") ++ for(table <- @holds, right <- @holding, do: "#{table}:#{right}")
                )
  @column_rights MapSet.new(
                   for({table, columns} <- @updates, column <- columns, do: "#{table}.#{column}:UPDATE") ++
                     for({table, columns} <- @inserts, column <- columns, do: "#{table}.#{column}:INSERT")
                 )

  # Lock not available, a deadlock, a catalog row two changed at once: tried again
  @retried ["55P03", "40P01", "XX000"]
  @tries 3
  @pause_ms 2_000

  defmodule Current do
    @moduledoc """
    How the role and its rights are now: whether it `exists`, whether it has an attribute only a superuser gives
    (`elevated`), whether the one who asks is a superuser (`caller_superuser`), its rights on whole tables
    (`table:PRIVILEGE`) and on single columns (`table.column:PRIVILEGE`), whether it may use the schema, and what the
    policy on `session_events` was made for (its comment).
    """

    defstruct exists: false,
              elevated: false,
              caller_superuser: false,
              tables: MapSet.new(),
              columns: MapSet.new(),
              schema_usage: false,
              policy: nil

    @type t :: %__MODULE__{
            exists: boolean(),
            elevated: boolean(),
            caller_superuser: boolean(),
            tables: MapSet.t(String.t()),
            columns: MapSet.t(String.t()),
            schema_usage: boolean(),
            policy: String.t() | nil
          }
  end

  @doc "The role as it is once `ensure/2` ran: nothing left to change but its login."
  @spec done(String.t()) :: Current.t()
  def done(role) do
    %Current{
      exists: true,
      tables: @table_rights,
      columns: @column_rights,
      schema_usage: true,
      policy: policy_mark(role)
    }
  end

  @doc "What the policy's comment says when it is made for `role`."
  @spec policy_mark(String.t()) :: String.t()
  def policy_mark(role), do: "#{role} may add #{Enum.join(@event_kinds, ", ")}"

  @doc "Whether `role` is a name such a role may have (it is written into statements as it is)."
  @spec role_name?(String.t()) :: boolean()
  def role_name?(role), do: Regex.match?(~r/\A[a-z_][a-z0-9_]{0,62}\z/, role)

  @doc """
  The statements that bring `role` to exactly its rights, with the SCRAM `verifier` of its password (never the password
  itself: a statement's text can end up in a log), from how things are (`now`).
  """
  @spec statements(String.t(), String.t(), Current.t()) :: [String.t()]
  def statements(role, verifier, %Current{} = now) do
    true = role_name?(role)
    true = Regex.match?(~r{\ASCRAM-SHA-256\$[0-9]+:[A-Za-z0-9+/=]+\$[A-Za-z0-9+/=]+:[A-Za-z0-9+/=]+\z}, verifier)
    login(role, verifier, now) ++ rights(role, now) ++ policy(role, now)
  end

  defp login(role, verifier, now) do
    # Back to no more than a login. Only a superuser may name these (the tracker with its own role isn't one: there the
    # compose service database-roles made it so)
    plain = "ALTER ROLE #{role} NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS"

    if(now.exists, do: [], else: ["CREATE ROLE #{role}"]) ++
      if(now.caller_superuser and now.elevated, do: [plain], else: []) ++
      ["ALTER ROLE #{role} LOGIN CONNECTION LIMIT #{@connection_limit} PASSWORD '#{verifier}'"] ++
      if(now.schema_usage, do: [], else: ["GRANT USAGE ON SCHEMA public TO #{role}"])
  end

  # Whatever it had before (a table it no longer needs, the whole of session_events): gone, then its own. What it hears
  # on the game servers is added, never read or changed here; the ID is always the table's own (V29)
  defp rights(role, now) do
    if MapSet.equal?(now.tables, @table_rights) and MapSet.equal?(now.columns, @column_rights) do
      []
    else
      revoked(role) ++
        ["GRANT SELECT ON #{Enum.join(@reads, ", ")} TO #{role}"] ++
        ["GRANT #{Enum.join(@holding, ", ")} ON #{Enum.join(@holds, ", ")} TO #{role}"] ++
        for({table, columns} <- @updates, do: "GRANT UPDATE (#{Enum.join(columns, ", ")}) ON #{table} TO #{role}") ++
        for({table, columns} <- @inserts, do: "GRANT INSERT (#{Enum.join(columns, ", ")}) ON #{table} TO #{role}")
    end
  end

  defp revoked(role) do
    [
      "REVOKE ALL ON ALL TABLES IN SCHEMA public FROM #{role}",
      "REVOKE ALL ON ALL SEQUENCES IN SCHEMA public FROM #{role}"
    ]
  end

  # Of the gateway's kinds only, for a session that is there (its foreign key, V29): the table's row-level security
  # (V28) lets a role add only what a policy allows. Made for this role (its name is a setting), in place of V28's for
  # every role; the tracker, the table's owner, isn't bound. Its comment says what it was made for
  defp policy(role, now) do
    if now.policy == policy_mark(role) do
      []
    else
      kinds = Enum.map_join(@event_kinds, ", ", &"'#{&1}'")

      [
        dropped_policy(),
        "CREATE POLICY #{@event_policy} ON session_events FOR INSERT TO #{role} WITH CHECK (kind IN (#{kinds}))",
        "COMMENT ON POLICY #{@event_policy} ON session_events IS '#{policy_mark(role)}'"
      ]
    end
  end

  defp dropped_policy, do: "DROP POLICY IF EXISTS #{@event_policy} ON session_events"

  @doc """
  Makes `role` with `password` and its rights, or brings it back to them (it may be there already, also without a login:
  the compose service database-roles makes it so). Refused for the login that runs it, for the tables' owner and for a
  superuser: their rights would be taken away. Why it couldn't be done, without the statements.
  """
  @spec ensure(String.t(), String.t()) :: :ok | {:error, String.t()}
  def ensure(role, password) do
    verifier = scram_verifier(password)

    changed(role, fn ->
      role |> statements(verifier, current(role)) |> Enum.each(&Repo.query!/1)
    end)
  end

  @doc """
  `role` is no longer the gateway's (no password for it is set any more): it can't log in, and has no rights and no
  policy left. Whether there was such a role; refused as `ensure/2` is.
  """
  @spec retire(String.t()) :: {:ok, boolean()} | {:error, String.t()}
  def retire(role) do
    changed(role, fn ->
      now = current(role)
      _ = if now.exists, do: Enum.each(retiring(role, now), &Repo.query!/1)
      {:ok, now.exists}
    end)
  end

  defp retiring(role, now) do
    policy = if now.policy == policy_mark(role), do: [dropped_policy()], else: []
    ["ALTER ROLE #{role} NOLOGIN"] ++ revoked(role) ++ policy
  end

  # In one transaction, unless `role` is one whose rights mustn't be touched
  defp changed(role, change) do
    if role_name?(role), do: tried(fn -> unless_own(role, change) end, 1), else: {:error, "Not a role name: #{role}"}
  end

  defp unless_own(role, change) do
    with :ok <- not_own(role), do: change.()
  end

  # A lock another one holds (a dump, a migration) a moment longer than the connection's limit: tried again
  defp tried(change, turn) do
    Database.transaction(change)
  rescue
    error in DatabaseError ->
      if error.sqlstate in @retried and turn < @tries,
        do: again(change, turn + 1),
        else: {:error, error.message}
  end

  defp again(change, turn) do
    Process.sleep(@pause_ms)
    tried(change, turn)
  end

  defp not_own(role) do
    [[current, superuser, owner]] =
      Database.rows(
        "SELECT current_user::text, (SELECT rolsuper FROM pg_roles WHERE rolname = $1), " <>
          "(SELECT tableowner::text FROM pg_tables WHERE schemaname = 'public' AND tablename = 'sessions')",
        [role]
      )

    cond do
      role == current -> refused(role, "that is the tracker's own login")
      role == owner -> refused(role, "it owns the tables")
      superuser == true -> refused(role, "it is a superuser")
      true -> :ok
    end
  end

  defp refused(role, why), do: {:error, "The gateway's database role can't be #{role}: #{why}"}

  @doc "How `role` and its rights are now (in the transaction it is asked in)."
  @spec current(String.t()) :: Current.t()
  def current(role) do
    case Database.rows(
           "SELECT rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls FROM pg_roles WHERE rolname = $1",
           [role]
         ) do
      [] -> %Current{}
      [[elevated]] -> rights_now(role, elevated)
    end
  end

  defp rights_now(role, elevated) do
    [[caller_superuser]] = Database.rows("SELECT rolsuper FROM pg_roles WHERE rolname = current_user")
    [[schema_usage]] = Database.rows("SELECT has_schema_privilege($1::text, 'public', 'USAGE')", [role])

    policy =
      Database.rows(
        "SELECT obj_description(p.oid, 'pg_policy') FROM pg_policy p " <>
          "WHERE p.polrelid = 'public.session_events'::regclass AND p.polname = '#{@event_policy}'"
      )

    %Current{
      exists: true,
      elevated: elevated,
      caller_superuser: caller_superuser,
      tables: table_rights(role),
      columns: column_rights(role),
      schema_usage: schema_usage,
      policy: policy |> List.flatten() |> List.first()
    }
  end

  defp table_rights(role) do
    texts(
      "SELECT c.relname::text || ':' || a.privilege_type FROM pg_class c " <>
        "JOIN pg_namespace n ON n.oid = c.relnamespace CROSS JOIN LATERAL aclexplode(c.relacl) a " <>
        "WHERE n.nspname = 'public' AND a.grantee = (SELECT oid FROM pg_roles WHERE rolname = $1)",
      role
    )
  end

  defp column_rights(role) do
    texts(
      "SELECT c.relname::text || '.' || t.attname::text || ':' || a.privilege_type FROM pg_attribute t " <>
        "JOIN pg_class c ON c.oid = t.attrelid JOIN pg_namespace n ON n.oid = c.relnamespace " <>
        "CROSS JOIN LATERAL aclexplode(t.attacl) a WHERE n.nspname = 'public' AND NOT t.attisdropped " <>
        "AND a.grantee = (SELECT oid FROM pg_roles WHERE rolname = $1)",
      role
    )
  end

  defp texts(statement, role), do: statement |> Database.rows([role]) |> List.flatten() |> MapSet.new()

  @doc """
  The SCRAM-SHA-256 verifier of `password` as PostgreSQL keeps it (`SCRAM-SHA-256$<iterations>:<salt>$<StoredKey>:
  <ServerKey>`, RFC 5802 and 7677): given in place of the password, PostgreSQL stores it as it is, and the password
  itself never travels in a statement. A password of printable ASCII is taken as it is (as SASLprep leaves it); any
  other is normalized (NFKC) first, as SASLprep does for most text.
  """
  @spec scram_verifier(String.t(), binary(), pos_integer()) :: String.t()
  def scram_verifier(password, salt \\ :crypto.strong_rand_bytes(16), iterations \\ 4096) do
    text = if Regex.match?(~r/\A[\x20-\x7e]*\z/, password), do: password, else: String.normalize(password, :nfkc)
    salted = :crypto.pbkdf2_hmac(:sha256, text, salt, iterations, 32)
    stored = :crypto.hash(:sha256, hmac(salted, "Client Key"))
    keys = "#{Base.encode64(stored)}:#{Base.encode64(hmac(salted, "Server Key"))}"
    "SCRAM-SHA-256$#{iterations}:#{Base.encode64(salt)}$#{keys}"
  end

  defp hmac(key, data), do: :crypto.mac(:hmac, :sha256, key, data)
end
