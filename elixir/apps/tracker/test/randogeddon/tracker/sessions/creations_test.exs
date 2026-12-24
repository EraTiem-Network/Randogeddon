defmodule Randogeddon.Tracker.Sessions.CreationsTest do
  # New sessions made in the background, as CreationTest.kt has them: against a real PostgreSQL (without
  # TEST_DATABASE_URL left out) and a fake gateway (`FakeGateway`): made up to its end, its ID taken from the checks
  # on; the same seed twice; locked slots; one that fails and one cancelled leave their ID free; what only
  # Administrators may; a stop of the tracker. The processes are the application's names: not async
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Sessions.LiveSessions
  alias Randogeddon.Tracker.Sessions.SessionOptions
  alias Randogeddon.Tracker.Sessions.SlotChanges
  alias Randogeddon.Tracker.Sessions.WorldPlan
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :tmp_dir

  setup_all do: SessionHarness.start_database("tracker_creations")

  setup %{tmp_dir: root} do
    parts = SessionHarness.start_sessions(root)
    ann = SessionHarness.account("Ann#{parts.n}")
    ben = SessionHarness.account("Ben#{parts.n}")
    Map.merge(parts, %{id: "brave-otter-#{parts.n}", ann: ann, ben: ben})
  end

  # What the form sends: Ann's two worlds, `user` plays both; `celeste`: the second one's plan
  defp request(id, user, celeste \\ %{}) do
    plan = %WorldPlan{name: "Ann-Celeste", user_ids: [user.id]}

    %{
      id: id,
      yamls: [
        %{file_name: "ann-hk.yaml", content: "name: Ann-HK\ngame: Hollow Knight\n"},
        %{file_name: "ann-celeste.yaml", content: "name: Ann-Celeste\ngame: Celeste\n"}
      ],
      worlds: [%WorldPlan{name: "Ann-HK", user_ids: [user.id]}, Map.merge(plan, celeste)],
      options: %SessionOptions{},
      ap_version: nil,
      seed: nil
    }
  end

  # The creation once it ended (10 s at most)
  defp ended(id, user, tries \\ 200) do
    case Creations.creation(id, user) do
      %{state: :running} when tries > 0 ->
        :ok = Process.sleep(50)
        ended(id, user, tries - 1)

      creation ->
        creation
    end
  end

  # The creation of `id`, held in its generation
  defp held(s, id, user, opts \\ []) do
    :ok = FakeGateway.hold(s.gateway, id, opts)
    creation = Creations.create(request(id, user), user)
    assert_receive {:generating, ^id}, 5_000
    creation
  end

  defp free?(id), do: SessionHarness.refused(fn -> Creations.check_id!(id) end) == :none

  test "a new session has its ID from the checks on, then its seed, its game server and its Session-Manager", s do
    %{id: id, ann: ann, ben: ben} = s
    creation = held(s, id, ann)
    assert {creation.id, creation.state, creation.creator} == {id, :running, ann.name}

    # Its ID is taken, for the form and for another creation; and Ann has one under way
    assert SessionHarness.refused(fn -> Creations.check_id!(id) end) == {409, :id_taken}
    assert SessionHarness.refused(fn -> Creations.create(request(id, ben), ben) end) == {409, :id_taken}
    again = request("calm-fox-#{s.n}", ann)
    assert SessionHarness.refused(fn -> Creations.create(again, ann) end) == {409, :creating_already}

    # How far it is, for its creator and for Administrators
    assert Creations.generation_progress(id).stage == "CHECKING"
    assert Creations.own_creation(ann).id == id
    assert Creations.creation(id, ben) == nil
    assert Creations.creation_log(id, 0, ben) == nil
    assert %{state: :running} = Creations.creation(id, %{ben | administrator: true})
    assert [%{text: "Creating MultiWorld."}] = Creations.creation_log(id, 0, ann).lines

    :ok = FakeGateway.release(s.gateway, id)
    assert %{state: :done, created: %{seed_name: seed, locked: []}, error: nil} = ended(id, ann)
    assert seed == "seed-#{id}"
    assert Sessions.by_id(id).seed_name == seed

    setup = SessionSetup.of(seed)
    assert setup.created_by == ann.id
    assert setup.roles[ann.id].role == "manager"
    assert setup.worlds == %{"Ann-HK" => [ann.name], "Ann-Celeste" => [ann.name]}
    assert Enum.sort(Map.keys(SlotPasswords.passwords(seed))) == ["Ann-Celeste", "Ann-HK"]
    assert Enum.empty?(SlotPasswords.locked(seed))
    assert FakeGateway.asked(s.gateway, "POST", "/internal/sessions/#{id}/server/start") == 1
    assert LiveSessions.get(id) != nil

    # One running session of their own each, by default
    assert SessionHarness.refused(fn -> Creations.create(again, ann) end) == {403, :session_limit}
  end

  test "a seed that is another session's already becomes no second one", %{id: id, ann: ann, ben: ben} = s do
    _first = Creations.create(request(id, ann), ann)
    assert %{state: :done} = ended(id, ann)

    other = "calm-fox-#{s.n}"
    :ok = FakeGateway.give(s.gateway, other, %{"seedName" => "seed-#{id}"})
    _second = Creations.create(request(other, ben), ben)
    assert %{state: :failed, error: %{problem: :seed_in_use}} = ended(other, ben)

    # The first session stays as it is; the second one's files are gone
    assert SessionSetup.of("seed-#{id}").created_by == ann.id
    assert Sessions.by_id(id).seed_name == "seed-#{id}"
    assert Sessions.by_id(other) == nil
    refute FakeGateway.has?(s.gateway, other)
  end

  test "a slot that starts locked has its password, and nobody connects it", %{id: id, ann: ann} = s do
    _creation = Creations.create(request(id, ann, %{locked: true}), ann)
    assert %{state: :done, created: %{locked: ["Ann-Celeste"]}} = ended(id, ann)

    # The passwords only for the worlds: the lock slot's comes with its room.json
    assert Enum.sort(Map.keys(SlotPasswords.passwords("seed-#{id}"))) == ["Ann-Celeste", "Ann-HK"]
    assert Enum.to_list(SlotPasswords.locked("seed-#{id}")) == ["Ann-Celeste"]

    path = "/internal/sessions/#{id}/generate"
    [body] = for {"POST", ^path, body} <- FakeGateway.calls(s.gateway), do: JSON.decode!(body)
    assert body["locked"] == ["Ann-Celeste"]
    assert body["apVersion"] == "0.6.8"
  end

  test "one that fails says why and leaves its ID free", %{id: id, ann: ann} = s do
    :ok = FakeGateway.give(s.gateway, id, %{"log" => ["Exception: no seed"]})
    _creation = Creations.create(request(id, ann), ann)
    failed = ended(id, ann)
    assert {failed.state, failed.created, failed.error.problem} == {:failed, nil, :generation_failed}
    assert failed.error.detail =~ "Exception: no seed"
    assert Sessions.by_id(id) == nil

    # Ann may create again, with the same ID too
    assert free?(id)
    _again = Creations.create(request(id, ann), ann)
    assert %{state: :done} = ended(id, ann)
  end

  test "one cancelled ends and leaves its ID free", %{id: id, ann: ann, ben: ben} = s do
    _creation = held(s, id, ann)
    # Nobody else's to cancel
    assert SessionHarness.refused(fn -> Creations.cancel(id, ben) end) == {404, :no_session}
    assert :ok = Creations.cancel(id, ann)
    assert %{state: :cancelled, created: nil, error: nil} = ended(id, ann)
    assert free?(id)
    assert Sessions.by_id(id) == nil

    # Its page has seen the end: it is forgotten
    assert :ok = Creations.cancel(id, ann)
    assert Creations.creation(id, ann) == nil
  end

  test "one the gateway doesn't know yet is cancelled here, and the gateway is told again", %{id: id, ann: ann} = s do
    _creation = held(s, id, ann, deaf: true)
    assert :ok = Creations.cancel(id, ann)
    assert %{state: :cancelled} = Creations.creation(id, ann)
    assert free?(id)
    assert told_twice?(s.gateway, "/internal/sessions/#{id}/generate", 100)
  end

  defp told_twice?(gateway, path, tries) do
    cond do
      FakeGateway.asked(gateway, "DELETE", path) >= 2 ->
        true

      tries == 0 ->
        false

      true ->
        :ok = Process.sleep(20)
        told_twice?(gateway, path, tries - 1)
    end
  end

  test "a generation ends with the tracker, at the gateway too", %{id: id, ann: ann} = s do
    _creation = held(s, id, ann, deaf: true)
    :ok = stop_supervised(Creations)
    assert FakeGateway.asked(s.gateway, "DELETE", "/internal/sessions/#{id}/generate") == 1
  end

  test "a request refused in its checks holds nothing", %{id: id, ann: ann} do
    unknown = %{request(id, ann) | worlds: [%WorldPlan{name: "Ann-HK2", user_ids: [ann.id]}]}
    assert SessionHarness.refused(fn -> Creations.create(unknown, ann) end) == {400, :not_in_yamls}
    nobody = request(id, ann, %{user_ids: []})
    assert SessionHarness.refused(fn -> Creations.create(nobody, ann) end) == {400, :slot_without_player}
    assert free?(id)
    assert Creations.own_creation(ann) == nil
  end

  test "an uploaded seed becomes a session, too late to cancel once it is being set up", %{id: id, ann: ann} = s do
    admin = %{ann | administrator: true}
    info = Creations.take_seed(%SeedUpload{file_name: "seed.zip", base64: "UEs="}, admin)
    assert info.token == FakeGateway.seed_token()

    asked = %{request(id, ann) | yamls: [], worlds: [%WorldPlan{name: "Ann-HK", user_ids: [ann.id]}], seed: info.token}
    # Only its uploader's
    other = %{SessionHarness.account("Cleo#{s.n}") | administrator: true}
    assert SessionHarness.refused(fn -> Creations.create(asked, other) end) == {410, :seed_gone}

    :ok = FakeGateway.hold(s.gateway, id)
    _creation = Creations.create(asked, admin)
    assert_receive {:generating, ^id}, 5_000
    assert SessionHarness.refused(fn -> Creations.cancel(id, admin) end) == {409, :cancel_too_late}
    :ok = FakeGateway.release(s.gateway, id)

    assert %{state: :done, created: %{seed_name: seed}} = ended(id, admin)
    assert SessionSetup.of(seed).worlds == %{"Ann-HK" => [ann.name]}
    assert Map.keys(SlotPasswords.passwords(seed)) == ["Ann-HK"]
    # Used up: no second session of it
    again = %{asked | id: "calm-fox-#{s.n}"}
    assert SessionHarness.refused(fn -> Creations.create(again, admin) end) == {410, :seed_gone}
  end

  test "an uploaded seed and Minecraft hosted here are only for Administrators", %{id: id, ann: ann, ben: ben} = s do
    seed = %SeedUpload{file_name: "seed.zip", base64: "UEs="}
    assert SessionHarness.refused(fn -> Creations.take_seed(seed, ben) end) == {403, :only_administrators_seed}
    by_token = %{request(id, ann) | yamls: [], seed: "0123456789abcdef0123456789abcdef"}
    assert SessionHarness.refused(fn -> Creations.create(by_token, ann) end) == {403, :only_administrators_seed}

    direct = request(id, ann, %{hosted: true, direct: true})
    assert SessionHarness.refused(fn -> Creations.create(direct, ann) end) == {403, :only_administrators}
    assert free?(id)

    # Whatever the session: they aren't told whether it is there
    by = %{administrator: false, name: ben.name}
    switch = fn -> SlotChanges.set_direct(s.admin, id, "Ann-Dig", true, by) end
    assert SessionHarness.refused(switch) == {403, :only_administrators}
  end
end
