defmodule Randogeddon.Tracker.Sessions.SessionLifecycleTest do
  # A session finished, reopened, deleted and its slots given to others, against a real PostgreSQL (without
  # TEST_DATABASE_URL left out) and a fake gateway (`FakeGateway`). The rules without a database are FinishTest's. The
  # processes are the application's names: not async
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionAdmin
  alias Randogeddon.Tracker.Sessions.SessionLifecycle
  alias Randogeddon.Tracker.Sessions.SlotChanges
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :tmp_dir

  setup_all do: SessionHarness.start_database("tracker_lifecycle")

  # The session: Mara made it and manages it, Piet plays it; Nia has no part in it
  setup %{tmp_dir: root} do
    parts = SessionHarness.start_sessions(root)
    [mara, piet, nia] = for name <- ~w(Mara Piet Nia), do: SessionHarness.account("#{name}#{parts.n}")
    id = SessionHarness.session(parts, "otter-#{parts.n}", mara, piet)
    Map.merge(parts, %{id: id, seed: "seed-#{id}", mara: mara, piet: piet, nia: nia})
  end

  defp finished?(id), do: LiveSession.finished?(LiveSessions.get(id))

  defp asked(s, method, rest), do: FakeGateway.asked(s.gateway, method, "/internal/sessions/#{s.id}#{rest}")

  test "finishing keeps the dashboard as it is and stops the game server; reopening brings it back", s do
    %{id: id, mara: mara} = s
    assert :ok = SessionLifecycle.finish_now(id, mara.name)
    assert finished?(id)
    state = SessionFinish.of(s.seed)
    assert {state.finished_by, state.due_at} == {mara.name, nil}
    assert Archives.read(id)["finishedBy"] == mara.name
    assert Archives.read(id)["summary"]["sessionId"] == id
    assert asked(s, "POST", "/server/stop") == 1
    assert SessionHarness.refused(fn -> SessionLifecycle.finish_now(id, mara.name) end) == {409, :already_finished}

    assert :ok = SessionLifecycle.reopen(id, mara)
    refute finished?(id)
    assert Archives.read(id) == nil
    assert SessionFinish.of(s.seed).finished_at == nil
    assert asked(s, "POST", "/server/start") == 1

    administrator = %{s.nia | administrator: true}
    assert SessionHarness.refused(fn -> SessionLifecycle.reopen(id, administrator) end) == {409, :not_finished}
  end

  test "a session reopened counts towards its creator's limit again", %{id: id, mara: mara} = s do
    :ok = SessionLifecycle.finish_now(id, mara.name)
    other = SessionHarness.session(s, "badger-#{s.n}", mara, s.piet)
    assert SessionHarness.refused(fn -> SessionLifecycle.reopen(id, mara) end) == {403, :session_limit}
    # Someone else is told whose limit it is; an Administrator may
    assert SessionHarness.refused(fn -> SessionLifecycle.reopen(id, s.nia) end) == {403, :creator_at_limit}
    assert finished?(id)
    assert :ok = SessionLifecycle.reopen(id, %{s.nia | administrator: true})
    refute finished?(id) or finished?(other)
  end

  test "a countdown is stopped, and without the game server's connection nothing finishes by itself", s do
    :ok = SessionFinish.set_due(s.seed, DateTime.add(DateTime.utc_now(), -60, :second))
    :ok = LiveSessions.refresh()
    assert :ok = SessionLifecycle.look(DateTime.utc_now())
    refute finished?(s.id)

    assert :ok = SessionLifecycle.cancel(s.id, s.mara.name)
    assert SessionFinish.of(s.seed).due_at == nil
  end

  test "an invitation nobody accepted goes with its session", s do
    invited = Users.invite("newbie#{s.n}@example.org")
    :ok = SlotChanges.set_players(s.admin, s.id, "Couch", players([s.piet.id, invited.id]), s.mara.name)
    :ok = SessionLifecycle.finish_now(s.id, s.mara.name)
    assert Users.account(invited.id) == nil
    assert Users.account(s.piet.id) != nil
  end

  defp players(ids), do: %{user_ids: ids, open: false, hosted: nil}

  test "who loses a slot loses its password", %{id: id, admin: admin, mara: mara, nia: nia} = s do
    before = SlotPasswords.passwords(s.seed)
    assert :ok = SlotChanges.set_players(admin, id, "Couch", players([s.piet.id, mara.id, nia.id]), mara.name)
    # Nia plays it too now: nobody lost it
    assert SlotPasswords.passwords(s.seed) == before

    assert :ok = SlotChanges.set_players(admin, id, "Couch", players([nia.id]), mara.name)
    now = SlotPasswords.passwords(s.seed)
    assert now["Couch"] != before["Couch"]
    assert now["Piet-HK"] == before["Piet-HK"]
    assert asked(s, "POST", "/slots/Couch/disconnect") == 1
    assert LiveSessions.get(id).setup.worlds["Couch"] == [nia.name]

    # Someone has to play it, and it has to be a slot
    nobody = fn -> SlotChanges.set_players(admin, id, "Couch", players([]), mara.name) end
    assert SessionHarness.refused(nobody) == {400, :slot_without_player}
    no_slot = fn -> SlotChanges.set_players(admin, id, "../Couch", players([nia.id]), mara.name) end
    assert SessionHarness.refused(no_slot) == {404, :not_possible}
  end

  test "a deleted session's files go for good, unless its auto-deletion is disabled", s do
    %{id: id, admin: admin, mara: mara} = s
    assert :ok = SessionAdmin.delete(admin, id, mara.name)
    assert FakeGateway.asked(s.gateway, "DELETE", "/internal/sessions/#{id}?purge=true") == 1
    assert {Sessions.by_id(id), LiveSessions.get(id)} == {nil, nil}
    assert SessionHarness.refused(fn -> SessionAdmin.delete(admin, id, mara.name) end) == {404, :no_session}
    # The accounts stay
    assert Users.account(mara.id) != nil

    other = SessionHarness.session(s, "badger-#{s.n}", mara, s.piet)
    :ok = SessionLifecycle.finish_now(other, mara.name)
    assert :ok = SessionAdmin.delete(admin, other, mara.name)
    assert FakeGateway.asked(s.gateway, "DELETE", "/internal/sessions/#{other}?purge=true") == 1
    assert {Sessions.by_id(other), Archives.read(other)} == {nil, nil}

    kept = SessionHarness.session(s, "heron-#{s.n}", mara, s.piet)
    :ok = SessionLifecycle.finish_now(kept, mara.name)
    :ok = SessionAdmin.set_keep(admin, kept, true, mara.name)
    assert :ok = SessionAdmin.delete(admin, kept, mara.name)
    assert FakeGateway.asked(s.gateway, "DELETE", "/internal/sessions/#{kept}") == 1
    assert {Sessions.by_id(kept), Archives.read(kept)} == {nil, nil}
  end

  test "finished sessions are deleted when their time has come, but for the ones kept", %{admin: admin} = s do
    kept = SessionHarness.session(s, "badger-#{s.n}", s.nia, s.piet)
    running = SessionHarness.session(s, "heron-#{s.n}", s.piet, s.nia)
    for id <- [s.id, kept], do: :ok = SessionLifecycle.finish_now(id, "Mara")
    :ok = SessionAdmin.set_keep(admin, kept, true, "Mara")

    # 90 days by default
    :ok = SessionAdmin.delete_due(admin, DateTime.add(DateTime.utc_now(), 89, :day))
    assert LiveSessions.get(s.id) != nil
    :ok = SessionAdmin.delete_due(admin, DateTime.add(DateTime.utc_now(), 91, :day))
    assert LiveSessions.get(s.id) == nil
    assert LiveSessions.get(kept) != nil
    assert LiveSessions.get(running) != nil
  end
end
