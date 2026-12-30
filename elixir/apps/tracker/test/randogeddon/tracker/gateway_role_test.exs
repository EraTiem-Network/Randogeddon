defmodule Randogeddon.Tracker.GatewayRoleTest do
  # The statements that give the gateway's database role exactly its rights, and its password's SCRAM verifier (against
  # a real PostgreSQL: gateway_role_database_test.exs)
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.GatewayRole
  alias Randogeddon.Tracker.GatewayRole.Current

  @role "randogeddon_gateway"

  setup_all do
    %{verifier: GatewayRole.scram_verifier("pw")}
  end

  defp starting(statements, start), do: Enum.filter(statements, &String.starts_with?(&1, start))

  test "it reads the sessions, the slot passwords and the settings, and writes only the session time, events and files",
       s do
    statements = GatewayRole.statements(@role, s.verifier, %Current{})
    assert hd(statements) == "CREATE ROLE randogeddon_gateway"

    assert starting(statements, "GRANT") == [
             "GRANT USAGE ON SCHEMA public TO randogeddon_gateway",
             "GRANT SELECT ON sessions, session_hosted_slots, slot_passwords, app_settings TO randogeddon_gateway",
             "GRANT SELECT, INSERT, UPDATE, DELETE ON session_files, session_file_parts, library_files, " <>
               "library_file_parts, prepared_packs, prepared_pack_parts TO randogeddon_gateway",
             "GRANT UPDATE (run_time_ms, counted_until) ON sessions TO randogeddon_gateway",
             # Never the ID: the table's own, always
             "GRANT INSERT (session, at_ms, kind, packet) ON session_events TO randogeddon_gateway"
           ]

    # What it had before is taken first
    revoke = Enum.find_index(statements, &String.starts_with?(&1, "REVOKE ALL ON ALL TABLES"))
    assert revoke < Enum.find_index(statements, &String.starts_with?(&1, "GRANT SELECT"))
    # A login, with a limit of connections
    assert [_login] = starting(statements, "ALTER ROLE randogeddon_gateway LOGIN CONNECTION LIMIT 6 PASSWORD")
  end

  test "the attributes only a superuser may name are asked for only if one runs them", s do
    elevated = %{GatewayRole.done(@role) | elevated: true}
    refute Enum.any?(GatewayRole.statements(@role, s.verifier, elevated), &(&1 =~ "NOCREATEDB"))
    by_superuser = GatewayRole.statements(@role, s.verifier, %{elevated | caller_superuser: true})
    assert Enum.any?(by_superuser, &(&1 =~ "NOCREATEDB NOCREATEROLE"))
  end

  test "it adds only the gateway's kinds of events, never a cheat", s do
    statements = GatewayRole.statements(@role, s.verifier, %Current{})

    assert starting(statements, "CREATE POLICY") == [
             "CREATE POLICY gateway_event_kinds ON session_events FOR INSERT TO randogeddon_gateway " <>
               "WITH CHECK (kind IN ('packet', 'start', 'stop'))"
           ]

    # The one before goes first; the new one says what it was made for
    assert Enum.map(Enum.take(statements, -3), &(&1 |> String.split(" ") |> hd())) == ["DROP", "CREATE", "COMMENT"]
  end

  test "at a start where everything is as it should be, only the login is set again", s do
    done = GatewayRole.done(@role)
    login = "ALTER ROLE randogeddon_gateway LOGIN CONNECTION LIMIT 6 PASSWORD '#{s.verifier}'"
    assert GatewayRole.statements(@role, s.verifier, done) == [login]
    # The policy made for another role (or V28's): made again, the rights left alone
    other = GatewayRole.statements(@role, s.verifier, %{done | policy: GatewayRole.policy_mark("old_gateway")})
    assert [_policy] = starting(other, "CREATE POLICY")
    assert starting(other, "REVOKE") ++ starting(other, "GRANT") == []
    # A right missing (a restore without them) or one too many: all of them again, the policy left alone
    missing = GatewayRole.statements(@role, s.verifier, %{done | columns: MapSet.new()})
    assert [_insert] = starting(missing, "GRANT INSERT")
    assert starting(missing, "CREATE POLICY") == []
    more = GatewayRole.statements(@role, s.verifier, %{done | tables: MapSet.put(done.tables, "users:SELECT")})
    assert [_revoke] = starting(more, "REVOKE ALL ON ALL TABLES")
  end

  test "the password never travels as text, only its SCRAM verifier", s do
    password = "it's; DROP TABLE users; --"
    statements = GatewayRole.statements(@role, GatewayRole.scram_verifier(password), %Current{})
    refute Enum.any?(statements, &(&1 =~ "DROP TABLE users"))
    assert_raise MatchError, fn -> GatewayRole.statements(@role, "plain-password", %Current{}) end
    assert_raise MatchError, fn -> GatewayRole.statements(@role, s.verifier <> "' --", %Current{}) end
    assert_raise MatchError, fn -> GatewayRole.statements("gateway; DROP TABLE users", s.verifier, %Current{}) end
    assert_raise MatchError, fn -> GatewayRole.statements("Gateway", s.verifier, %Current{}) end
    assert {:error, "Not a role name: Gateway"} = GatewayRole.ensure("Gateway", password)
  end

  test "the verifier is SCRAM-SHA-256's, as another implementation makes it" do
    # Python's hashlib.pbkdf2_hmac and hmac, by RFC 7677's steps
    assert GatewayRole.scram_verifier("pencil", :binary.list_to_bin(Enum.to_list(0..15))) ==
             "SCRAM-SHA-256$4096:AAECAwQFBgcICQoLDA0ODw==$zHCdol2044/ZyWzPLi7oxApCkamKw9Z+E4U/QApd/5Y=:" <>
               "dd5peBOitVnLNFu7VmwP+HiDaaw4OUCv396eVCWhYiE="

    # A new salt each time
    assert GatewayRole.scram_verifier("pencil") != GatewayRole.scram_verifier("pencil")
  end
end
