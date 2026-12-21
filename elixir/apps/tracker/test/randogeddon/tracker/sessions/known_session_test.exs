defmodule Randogeddon.Tracker.Sessions.KnownSessionTest do
  # LiveSessionsTest.kt's `personIn` cases; who plays which slot, someone's part in a session and its Session-Managers;
  # what the directory answers the login guards and the accounts (without a database: a directory of the test's)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.Sessions.SessionRecord
  alias Randogeddon.Core.Stores.SessionSetup.RoleEntry
  alias Randogeddon.Core.Stores.SessionSetup.Setup
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Tracker.Sessions.Directory
  alias Randogeddon.Tracker.Sessions.KnownSession
  alias Randogeddon.Tracker.Sessions.SessionProblemError

  @alice %User{id: "id-alice", name: "Alice-HK", password_hash: "hash"}
  @bob %User{id: "id-bob", name: "Bob", password_hash: "hash"}
  @ada %User{id: "id-ada", name: "Ada", password_hash: "hash", administrator: true}

  # Its archive (or a seed from before) names its slots as people
  defp archived, do: ["Alice-HK", "Bob-SM64"]

  defp setup_of(options, members \\ %{}) do
    at = ~N[1970-01-01 00:00:00]
    %Setup{seed_name: "seed", ap_version: "0.6.8", options: options, created_at: at, worlds: %{}, members: members}
  end

  defp session(id, setup, created_at \\ ~N[2026-12-01 20:00:00]) do
    record = %SessionRecord{id: id, seed_name: "seed-#{id}", created_at: created_at, ap_version: nil, finished_at: nil}
    KnownSession.new(record, setup)
  end

  test "a session made in the panel knows its players by their accounts, never by a name alone" do
    # Every slot open to all: no members, and an account named like a slot isn't a player for that
    assert KnownSession.person_in(setup_of("{}"), @alice, &archived/0) == nil
    assert KnownSession.person_in(setup_of("{}", %{"id-bob" => "Bobby"}), @bob, &archived/0) == "Bobby"
    assert KnownSession.person_in(setup_of("{}", %{"id-bob" => "Bobby"}), @alice, &archived/0) == nil
  end

  test "a seed from before knows its players by name" do
    assert KnownSession.person_in(nil, @alice, &archived/0) == "Alice-HK"
    assert KnownSession.person_in(setup_of(nil), @alice, &archived/0) == "Alice-HK"
    assert KnownSession.person_in(setup_of(nil), %{@alice | name: "alice-hk"}, &archived/0) == "Alice-HK"
    assert KnownSession.person_in(setup_of(nil), @bob, &archived/0) == nil
    # With members of its own: by them
    assert KnownSession.person_in(setup_of(nil, %{"id-bob" => "Bob"}), @alice, &archived/0) == nil
  end

  test "its people by name, each one's slots by name; the open and the hosted slots as if one person played them" do
    worlds = %{"Zed-HK" => ["zoe", "Adam"], "alpha-Yacht" => ["Mia"], "Couch" => ["Adam"], "Dig" => ["Adam"]}

    setup = %{
      setup_of("{}", %{"id-adam" => "Adam", "id-mia" => "Mia", "id-zoe" => "zoe"})
      | worlds: worlds,
        hosted: MapSet.new(["Dig"]),
        open: MapSet.new(["Party", "Dig"])
    }

    people = KnownSession.people(session("brave-otter", setup))

    assert people == [
             {"Adam", ["Couch", "Zed-HK"]},
             {"Mia", ["alpha-Yacht"]},
             {"zoe", ["Zed-HK"]},
             {"Everyone", ["Party"]},
             {"Hosted", ["Dig"]}
           ]

    assert KnownSession.slots_of(people, "Adam") == ["Couch", "Zed-HK"]
    assert KnownSession.slots_of(people, "Nobody") == []
    # Without slots in its setup: the archive's people (a later step), none here
    assert KnownSession.people(session("quiet-fox", setup_of("{}"))) == []
    assert KnownSession.people(session("old-heron", nil)) == []
  end

  test "someone's part: their role, else a player if they play it; its Session-Managers" do
    roles = %{
      "id-ada" => %RoleEntry{role: "manager", name: "Ada"},
      "id-bob" => %RoleEntry{role: "watcher", name: "Bob"},
      "id-odd" => %RoleEntry{role: "player", name: "Odd"}
    }

    setup = %{setup_of("{}", %{"id-alice" => "Alice", "id-bob" => "Bob"}) | roles: roles}
    session = session("brave-otter", setup)
    assert KnownSession.role_of(session, @ada) == "manager"
    assert KnownSession.role_of(session, @bob) == "watcher"
    assert KnownSession.role_of(session, @alice) == "player"
    assert KnownSession.role_of(session, %User{id: "id-odd", name: "Odd", password_hash: "hash"}) == nil
    assert KnownSession.managers(session) == ["id-ada"]
    assert KnownSession.person_of(session, @alice) == "Alice"
    assert KnownSession.role_entry(session, "id-bob").name == "Bob"
    assert KnownSession.managers(session("old-heron", nil)) == []
  end

  test "the directory: who sees a session and their part in it, what each manages and plays, an ID that is none" do
    roles = %{"id-bob" => %RoleEntry{role: "manager", name: "Bob"}}
    managed = %{setup_of("{}", %{"id-alice" => "Alice"}) | roles: roles}
    newer = session("brave-otter", managed, ~N[2026-12-02 20:00:00])
    older = session("quiet-fox", managed)
    me = self()

    directory = %Directory{
      get: fn id ->
        send(me, {:get, id})
        Enum.find([newer, older], &(&1.id == id))
      end,
      all: fn -> [newer, older] end
    }

    assert Directory.may_see?(directory, @alice, "brave-otter")
    refute Directory.may_see?(directory, @alice, "no-such-one")
    assert Directory.may_see?(directory, @ada, "no-such-one")
    assert Directory.role_in(directory, @bob, "quiet-fox") == "manager"
    assert Directory.managed_by(directory, "id-bob") == ["brave-otter", "quiet-fox"]
    assert Directory.managed_by(directory, "id-alice") == []
    assert Directory.sessions_of(directory) == %{"id-alice" => ["brave-otter", "quiet-fox"]}
    assert Directory.refresh(directory) == :ok

    # An ID that can't be a session's isn't looked up
    flush_gets()
    problem = assert_raise SessionProblemError, fn -> Directory.require!(directory, "No_Such!") end
    assert {problem.status, problem.refusal.problem, problem.refusal.args} == {404, :no_session, %{"id" => "No_Such!"}}
    refute_received {:get, _id}
    assert_raise SessionProblemError, fn -> Directory.require!(directory, "no-such-one") end
    assert Directory.require!(directory, "quiet-fox") == older
  end

  defp flush_gets do
    receive do
      {:get, _id} -> flush_gets()
    after
      0 -> :ok
    end
  end
end
