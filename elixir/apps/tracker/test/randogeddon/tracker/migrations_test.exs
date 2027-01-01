defmodule Randogeddon.Tracker.MigrationsTest do
  # The schema by the tracker's Ecto migrations against Flyway's SQL files (1 to 31) and the ones since: the same, read
  # from PostgreSQL's catalog (one database made each way); a database Flyway made handed over; what stops the start;
  # two trackers starting at once
  use ExUnit.Case, async: false

  alias Randogeddon.Core.TestDatabase
  alias Randogeddon.Tracker.Flyway
  alias Randogeddon.Tracker.Migrations
  alias Randogeddon.Tracker.Migrations.Result

  @moduletag :database
  @moduletag timeout: 600_000

  @flyway Enum.to_list(1..31)
  # The tracker's own, after Flyway's
  @since [32, 33, 34, 35, 36, 37, 38, 39, 40, 41, 42]
  @latest List.last(@since)

  @own_tables "('flyway_schema_history', 'schema_migrations')"

  # Everything of the schema, as text: what a difference in the migrations would change
  @catalog [
    columns: """
    SELECT table_name::text, column_name::text, ordinal_position::text, data_type::text, udt_name::text,
           coalesce(character_maximum_length::text, ''), coalesce(numeric_precision::text, ''),
           coalesce(column_default::text, ''), is_nullable::text, coalesce(is_identity::text, ''),
           coalesce(identity_generation::text, ''), coalesce(is_generated::text, ''),
           coalesce(generation_expression::text, ''), coalesce(collation_name::text, '')
    FROM information_schema.columns
    WHERE table_schema = 'public' AND table_name NOT IN #{@own_tables}
    ORDER BY 1, 3
    """,
    relations: """
    SELECT relname::text, relkind::text, relpersistence::text, relrowsecurity::text, relforcerowsecurity::text,
           coalesce(relacl::text, ''), pg_get_userbyid(relowner)::text
    FROM pg_class
    WHERE relnamespace = 'public'::regnamespace AND relname NOT IN #{@own_tables}
      AND relname NOT IN ('flyway_schema_history_pk', 'flyway_schema_history_s_idx', 'schema_migrations_pkey')
    ORDER BY 1
    """,
    constraints: """
    SELECT conrelid::regclass::text, conname::text, contype::text, pg_get_constraintdef(oid, true),
           condeferrable::text, condeferred::text
    FROM pg_constraint
    WHERE connamespace = 'public'::regnamespace AND conrelid::regclass::text NOT IN #{@own_tables}
    ORDER BY 1, 2
    """,
    indexes: """
    SELECT tablename::text, indexname::text, indexdef
    FROM pg_indexes
    WHERE schemaname = 'public' AND tablename NOT IN #{@own_tables}
    ORDER BY 1, 2
    """,
    sequences: """
    SELECT sequence_name::text, data_type::text, start_value::text, minimum_value::text, maximum_value::text,
           increment::text, cycle_option::text
    FROM information_schema.sequences
    WHERE sequence_schema = 'public'
    ORDER BY 1
    """,
    functions: """
    SELECT proname::text, pg_get_function_identity_arguments(oid), pg_get_functiondef(oid)
    FROM pg_proc
    WHERE pronamespace = 'public'::regnamespace AND prokind IN ('f', 'p')
    ORDER BY 1, 2
    """,
    triggers: """
    SELECT tgrelid::regclass::text, tgname::text, pg_get_triggerdef(oid, true), tgenabled::text
    FROM pg_trigger
    WHERE NOT tgisinternal
    ORDER BY 1, 2
    """,
    views: """
    SELECT viewname::text, definition
    FROM pg_views
    WHERE schemaname = 'public'
    ORDER BY 1
    """,
    policies: """
    SELECT tablename::text, policyname::text, permissive::text, roles::text, cmd::text, coalesce(qual, ''),
           coalesce(with_check, '')
    FROM pg_policies
    WHERE schemaname = 'public'
    ORDER BY 1, 2
    """,
    comments: """
    SELECT o.type, o.identity, d.description
    FROM pg_description d, LATERAL pg_identify_object(d.classoid, d.objoid, d.objsubid) o
    WHERE o.identity LIKE '%public.%'
    ORDER BY 1, 2
    """,
    types: """
    SELECT typname::text, typtype::text, coalesce(pg_catalog.format_type(typbasetype, typtypmod), '')
    FROM pg_type
    WHERE typnamespace = 'public'::regnamespace AND typtype IN ('d', 'e')
    ORDER BY 1
    """,
    # What a migration puts into a table (V9: the sessions one may start)
    settings: "SELECT key::text, value::text FROM app_settings ORDER BY 1"
  ]

  setup_all do
    flyway = TestDatabase.create_empty("tracker_flyway")
    on_exit(fn -> TestDatabase.drop_database(flyway) end)
    :ok = Flyway.apply_files(flyway)
    :ok = apply_since(flyway)
    %{flyway_catalog: catalog(flyway)}
  end

  # The migrations since Flyway, on the database it made
  defp apply_since(name) do
    flyway_history(name, @flyway)
    {:ok, %Result{handed_over: 31, applied: @since}} = run(name)
    :ok
  end

  defp new_database(prefix) do
    name = TestDatabase.create_empty(prefix)
    on_exit(fn -> TestDatabase.drop_database(name) end)
    name
  end

  defp run(name), do: Migrations.run(TestDatabase.superuser_options(name))

  defp catalog(name) do
    with_connection(name, fn conn ->
      Map.new(@catalog, fn {part, sql} -> {part, Postgrex.query!(conn, sql, []).rows} end)
    end)
  end

  defp query(name, sql), do: with_connection(name, fn conn -> Postgrex.query!(conn, sql, []).rows end)

  defp with_connection(name, fun) do
    {:ok, conn} = Postgrex.start_link(TestDatabase.superuser_options(name))

    try do
      fun.(conn)
    after
      GenServer.stop(conn)
    end
  end

  defp ecto_versions(name), do: name |> query("SELECT version FROM schema_migrations ORDER BY 1") |> List.flatten()

  defp table?(name, table), do: query(name, "SELECT to_regclass('#{table}') IS NOT NULL") == [[true]]

  # Flyway's history table as Flyway 11 makes it on PostgreSQL, with a successful row for each of `versions` and, if
  # given, a failed one after them
  defp flyway_history(name, versions, failed \\ nil) do
    rows =
      Enum.map(versions, &{&1, true}) ++
        if(failed, do: [{failed, false}], else: [])

    values =
      rows
      |> Enum.with_index(1)
      |> Enum.map_join(",\n", fn {{version, success}, rank} ->
        "(#{rank}, '#{version}', 'migration #{version}', 'SQL', 'V#{version}__migration.sql', 0, " <>
          "'randogeddon_tracker', 1, #{success})"
      end)

    :ok =
      TestDatabase.run_script(name, """
      CREATE TABLE flyway_schema_history (
        installed_rank INT NOT NULL CONSTRAINT flyway_schema_history_pk PRIMARY KEY,
        version VARCHAR(50),
        description VARCHAR(200) NOT NULL,
        type VARCHAR(20) NOT NULL,
        script VARCHAR(1000) NOT NULL,
        checksum INT,
        installed_by VARCHAR(100) NOT NULL,
        installed_on TIMESTAMP NOT NULL DEFAULT now(),
        execution_time INT NOT NULL,
        success BOOLEAN NOT NULL
      );
      CREATE INDEX flyway_schema_history_s_idx ON flyway_schema_history (success);
      INSERT INTO flyway_schema_history
        (installed_rank, version, description, type, script, checksum, installed_by, execution_time, success)
      VALUES #{values};
      """)
  end

  test "the tracker's migrations are its own, numbered on from Flyway's files" do
    known = Migrations.known_versions(Migrations.path())
    assert known == @flyway ++ @since
    assert Enum.map(Flyway.files(), &Flyway.version/1) == @flyway
  end

  test "a new database gets every migration, and the same schema as Flyway's files give", context do
    name = new_database("tracker_ecto")
    assert {:ok, %Result{handed_over: nil, applied: applied, version: @latest}} = run(name)
    assert applied == @flyway ++ @since
    assert ecto_versions(name) == @flyway ++ @since

    ecto = catalog(name)

    for {part, rows} <- context.flyway_catalog do
      assert {part, ecto[part]} == {part, rows}
    end

    # Something to compare: the tables and their columns are there
    assert length(ecto.columns) > 50
    assert ecto.settings != []

    # Started again: nothing to do
    assert run(name) == {:ok, %Result{handed_over: nil, applied: [], version: @latest}}
  end

  test "a database Flyway made is handed over, only what came since runs", context do
    name = new_database("tracker_handover")
    :ok = Flyway.apply_files(name)
    flyway_history(name, @flyway)
    # A row of its own: a migration that ran again would fail or add one more
    :ok = TestDatabase.run_script(name, "INSERT INTO app_settings (key, value) VALUES ('handed_over', 'yes')")

    assert run(name) == {:ok, %Result{handed_over: 31, applied: @since, version: @latest}}
    assert ecto_versions(name) == @flyway ++ @since
    assert Map.delete(catalog(name), :settings) == Map.delete(context.flyway_catalog, :settings)
    assert query(name, "SELECT value FROM app_settings WHERE key = 'handed_over'") == [["yes"]]
    # Flyway's history is left as it was (the database's own record)
    assert query(name, "SELECT count(*) FROM flyway_schema_history") == [[31]]

    # Once: the next start finds Ecto's table
    assert run(name) == {:ok, %Result{handed_over: nil, applied: [], version: @latest}}
  end

  test "a failed migration in Flyway's history stops the start" do
    name = new_database("tracker_failed")
    flyway_history(name, Enum.to_list(1..30), 31)

    assert {:error, message} = run(name)
    assert message =~ "failed migration (31)"
    refute table?(name, "schema_migrations")
  end

  test "a Flyway version past the tracker's migrations stops the start" do
    name = new_database("tracker_newer")
    flyway_history(name, Enum.to_list(1..(@latest + 1)))

    assert {:error, message} = run(name)
    assert message =~ "version #{@latest + 1}, past the tracker's migrations (up to #{@latest})"
    refute table?(name, "schema_migrations")
  end

  test "two trackers starting at once on a Flyway database: one hands over and migrates, the other waits", context do
    name = new_database("tracker_concurrent")
    :ok = Flyway.apply_files(name, Enum.take(Flyway.files(), 30))
    flyway_history(name, Enum.to_list(1..30))

    results =
      [fn -> run(name) end, fn -> run(name) end]
      |> Enum.map(&Task.async/1)
      |> Task.await_many(300_000)
      |> Enum.sort_by(fn {:ok, result} -> length(result.applied) end, :desc)

    assert results == [
             {:ok, %Result{handed_over: 30, applied: [31 | @since], version: @latest}},
             {:ok, %Result{handed_over: nil, applied: [], version: @latest}}
           ]

    assert ecto_versions(name) == @flyway ++ @since
    assert catalog(name) == context.flyway_catalog
  end
end
