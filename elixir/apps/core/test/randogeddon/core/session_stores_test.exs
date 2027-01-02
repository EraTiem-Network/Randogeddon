defmodule Randogeddon.Core.SessionStoresTest do
  # The sessions' stores as the tracker uses them, against a real PostgreSQL (without TEST_DATABASE_URL left out),
  # connected as the tables' owner (the tracker's login). What the gateway's role doesn't run (StoresTest has the rest):
  # setups, roles, share links, cheats, snapshots, the finish, slot passwords and IDs, the sessions each account created
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.CheatLog
  alias Randogeddon.Core.Stores.CheatLog.CheatEntry
  alias Randogeddon.Core.Stores.Invitations
  alias Randogeddon.Core.Stores.SessionEvents
  alias Randogeddon.Core.Stores.SessionFinish
  alias Randogeddon.Core.Stores.SessionFinish.FinishState
  alias Randogeddon.Core.Stores.SessionReads
  alias Randogeddon.Core.Stores.SessionRoles
  alias Randogeddon.Core.Stores.SessionRows
  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.SessionSetup.RoleEntry
  alias Randogeddon.Core.Stores.SessionSnapshots
  alias Randogeddon.Core.Stores.SessionSnapshots.Snapshot
  alias Randogeddon.Core.Stores.SessionTime
  alias Randogeddon.Core.Stores.SessionTime.RunTime
  alias Randogeddon.Core.Stores.ShareLinks
  alias Randogeddon.Core.Stores.ShareLinks.ShareLinkInfo
  alias Randogeddon.Core.Stores.SlotPasswords
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.TestDatabase

  @moduletag :database

  @t0 ~U[2026-11-13 20:00:00.000000Z]

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty("sessions")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 4))
      start_supervised!(Repo)
      :ok
    end
  end

  defp at(seconds), do: DateTime.add(@t0, seconds, :second)
  defp naive(seconds), do: seconds |> at() |> DateTime.to_naive()

  # A seed's bare session, as the host's CLI makes one
  defp bare(seed), do: SlotPasswords.ensure(seed, [], fn -> "pw" end, create: true)

  defp set_up_sessions(ids) do
    for id <- ids, do: assert(SessionSetup.create(id, "seed-#{id}", "0.6.8", "{}", %{}))
  end

  defp user(name), do: Users.create(name, "hash")

  # The finished sessions of this test's (the others' finish in the same database)
  defp finished, do: Enum.filter(SessionFinish.finished(), &(&1.seed_name in ["111", "222"]))

  test "a session keeps its worlds, shared ones too, and deleting it keeps the users" do
    alice = user("Alice")
    bob = user("Bob")
    worlds = %{"Alice-HK" => [alice.id], "Couch-Coop" => [alice.id, bob.id], "Solo" => []}
    assert SessionSetup.create("friday-chaos", "seed1", "0.6.8", ~s({"hintCost":5}), worlds)
    SlotPasswords.ensure("seed1", ["Alice-HK", "Couch-Coop"], fn -> "pw" end)

    setup = SessionSetup.of("seed1")
    assert setup.ap_version == "0.6.8"
    assert setup.options == ~s({"hintCost":5})
    assert setup.worlds["Alice-HK"] == ["Alice"]
    assert MapSet.new(setup.worlds["Couch-Coop"]) == MapSet.new(["Alice", "Bob"])
    assert Sessions.id_of("seed1") == "friday-chaos"
    assert Sessions.by_id("friday-chaos").seed_name == "seed1"

    assert SessionSetup.delete("seed1")
    assert Sessions.by_id("friday-chaos") == nil
    assert SessionSetup.of("seed1") == nil
    assert SlotPasswords.passwords("seed1") == %{}
    assert MapSet.subset?(MapSet.new(["Alice", "Bob"]), MapSet.new(Users.active(), & &1.name))
  end

  test "the session time is read" do
    bare("seed-time")
    :ok = SessionTime.started("seed-time", at(0))
    :ok = SessionTime.stopped("seed-time", at(45))
    assert SessionTime.of("seed-time") == %RunTime{run_time_ms: 45_000, counted_until: nil}
    assert SessionTime.of("unknown") == nil
  end

  test "a session's snapshot is kept live, made final once it finished, reopened, and goes with the session" do
    set_up_sessions(["kept-otter", "done-heron", "old-fox"])
    assert SessionSnapshots.of("kept-otter") == nil
    assert SessionSnapshots.save_live("kept-otter", 1_000, ~s({"live":1}))
    assert SessionSnapshots.of("kept-otter") == %Snapshot{json: ~s({"live":1}), final: false, at_ms: 1_000}
    assert SessionSnapshots.save_live("kept-otter", 2_000, ~s({"live":2}))
    assert SessionSnapshots.of("kept-otter").json == ~s({"live":2})
    refute Map.has_key?(SessionSnapshots.finals(), "kept-otter")
    # Finished: its archive, which a live one doesn't replace
    :ok = SessionSnapshots.save_final("kept-otter", 3_000, ~s({"final":1}))
    refute SessionSnapshots.save_live("kept-otter", 4_000, ~s({"live":3}))
    assert SessionSnapshots.of("kept-otter") == %Snapshot{json: ~s({"final":1}), final: true, at_ms: 3_000}
    assert SessionSnapshots.finals()["kept-otter"] == ~s({"final":1})
    # Reopened: live again
    :ok = SessionSnapshots.reopen("kept-otter")
    assert SessionSnapshots.save_live("kept-otter", 5_000, ~s({"live":4}))
    assert SessionSnapshots.of("kept-otter").final == false
    # A final one for a session that had none yet
    :ok = SessionSnapshots.save_final("done-heron", 6_000, ~s({"final":2}))
    assert SessionSnapshots.of("done-heron").final
    # A row with only the history of before 0.19.10 has no snapshot; one without a state leaves the history
    assert SessionSnapshots.baseline("old-fox") == nil
    before = "INSERT INTO session_snapshots (session, at_ms, baseline) VALUES ($1, $2, $3)"
    _ = Database.transaction(fn -> Database.rows(before, ["old-fox", 7_000, ~s({"history":1})]) end)
    assert SessionSnapshots.baseline("old-fox") == ~s({"history":1})
    assert SessionSnapshots.of("old-fox") == nil
    assert SessionSnapshots.save_live("old-fox", 9_000, ~s({"live":5}))
    assert SessionSnapshots.baseline("old-fox") == ~s({"history":1})
    # With the state its events are replayed onto, and up to which event it was heard
    assert SessionSnapshots.save_live("kept-otter", 11_000, ~s({"live":6}), ~s({"state":1}), 42)
    assert SessionSnapshots.baseline("kept-otter") == ~s({"state":1})
    assert SessionSnapshots.events_until("kept-otter") == 42
    # (The gateway's role reads none of it: StoresTest)
    for session <- ["kept-otter", "done-heron", "old-fox"], do: :ok = SessionSnapshots.delete(session)
    assert SessionSnapshots.of("kept-otter") == nil
    assert SessionSnapshots.baseline("old-fox") == nil
  end

  test "a session finishes, is listed as finished, and can be reopened" do
    bare("111")
    bare("222")
    assert SessionFinish.of("111") == %FinishState{finished_at: nil, finished_by: nil, due_at: nil, keep: false}
    assert SessionFinish.of("unknown") == nil

    :ok = SessionFinish.set_due("111", at(120))
    assert SessionFinish.of("111").due_at == naive(120)
    :ok = SessionFinish.finish("111", nil, at(120))
    :ok = SessionFinish.finish("222", "Ada", at(300))
    assert SessionFinish.of("111") == %FinishState{finished_at: naive(120), finished_by: nil, due_at: nil, keep: false}
    # The newest first
    assert Enum.map(finished(), &{&1.seed_name, &1.finished_by}) == [{"222", "Ada"}, {"111", nil}]

    assert SessionFinish.set_keep("111", true)
    assert SessionFinish.of("111").keep
    assert SessionFinish.of("111").retained_since == nil
    # Enabled again: the retention counts from then
    assert SessionFinish.set_keep("111", false, at(900))

    assert SessionFinish.of("111") == %FinishState{
             finished_at: naive(120),
             finished_by: nil,
             due_at: nil,
             keep: false,
             retained_since: naive(900)
           }

    assert Enum.find(SessionFinish.finished(), &(&1.seed_name == "111")).retained_since == naive(900)
    refute SessionFinish.set_keep("unknown", true)
    :ok = SessionFinish.reopen("222")
    assert SessionFinish.of("222") == %FinishState{finished_at: nil, finished_by: nil, due_at: nil, keep: false}
    assert Enum.map(finished(), & &1.seed_name) == ["111"]
  end

  test "a finish keeps its archive in the same step, a reopening makes it live again" do
    set_up_sessions(["archived-owl"])
    :ok = SessionFinish.finish("seed-archived-owl", "Ada", at(0), ~s({"final":true}))
    assert %Snapshot{json: ~s({"final":true}), final: true} = SessionSnapshots.of("archived-owl")
    :ok = SessionFinish.reopen("seed-archived-owl")
    assert SessionSnapshots.of("archived-owl").final == false
  end

  test "the cheats are kept per session, the newest first, and go with it" do
    bare("c111")
    bare("c222")
    :ok = CheatLog.add("c111", %CheatEntry{at: @t0, admin: "Ada", action: "ITEM", slot_name: "Alice-HK", value: "Claw"})
    :ok = CheatLog.add("c111", %CheatEntry{at: at(5), admin: "Ada", action: "RELEASE", slot_name: "Bob", value: nil})
    :ok = CheatLog.add("c222", %CheatEntry{at: @t0, admin: "Bea", action: "ITEM", slot_name: "X", value: "Y"})
    :ok = CheatLog.add("nothing", %CheatEntry{at: @t0, admin: "Bea", action: "ITEM", slot_name: "X", value: "Y"})
    assert Enum.map(CheatLog.of("c111"), & &1.action) == ["RELEASE", "ITEM"]

    assert List.last(CheatLog.of("c111")) ==
             %CheatEntry{at: @t0, admin: "Ada", action: "ITEM", slot_name: "Alice-HK", value: "Claw"}

    assert SessionSetup.delete("c111")
    assert CheatLog.of("c111") == []
    assert length(CheatLog.of("c222")) == 1
  end

  test "a cheat for several keeps how many it took and each of them, any other cheat neither" do
    bare("c333")
    values = ["5 × Small Key", "Bow", "Lamp\nwith a break"]
    # Several slots in one line, longer than the slot's column took before V31
    slots = Enum.map_join(1..6, ", ", &"Slot-Number-#{&1}")
    several = %CheatEntry{at: @t0, admin: "Ada", action: "ITEM", slot_name: "Alice-HK", value: "5 × Small Key, Bow"}
    :ok = CheatLog.add("c333", %{several | count: 7, values: values})

    two = %CheatEntry{at: at(5), admin: "Ada", action: "LOCATION", slot_name: slots, value: "A · Chest"}
    :ok = CheatLog.add("c333", %{two | by_role: "support", count: 2, values: ["A · Chest", "B · Shelf"]})
    single = %CheatEntry{at: at(9), admin: "Ada", action: "ITEM", slot_name: "Alice-HK", value: "Mantis Claw"}
    :ok = CheatLog.add("c333", single)

    [read_single, read_two, read_several] = CheatLog.of("c333")
    assert read_single == single
    assert {read_single.count, read_single.values} == {1, []}
    assert read_two.slot_name == slots
    assert {read_two.values, read_two.by_role} == {["A · Chest", "B · Shelf"], "support"}
    # One a line: a line break in a value doesn't make two
    assert {read_several.count, read_several.values} == {7, ["5 × Small Key", "Bow", "Lampwith a break"]}
  end

  test "sessions have IDs, each one once, and a seed from before gets s-seed" do
    # A seed from before Phase 4: its bare session, made by the host's CLI
    SlotPasswords.ensure("12345", ["Alice-HK"], fn -> "pw" end, now: at(-86_400), create: true)
    assert Sessions.id_of("12345") == "s-12345"
    assert SessionSetup.create("brave-otter", "678", "0.6.8", "{}", %{}, now: at(-86_340))
    ids = Enum.map(Sessions.all(), & &1.id)
    assert Enum.find_index(ids, &(&1 == "brave-otter")) < Enum.find_index(ids, &(&1 == "s-12345"))
    assert Sessions.by_id("brave-otter").ap_version == "0.6.8"
    assert Sessions.by_id("nobody") == nil
    # An ID is taken once; a seed set up in the panel stays as it is
    assert_raise DatabaseError, fn -> SessionSetup.create("brave-otter", "999", "0.6.8", "{}", %{}) end
    refute SessionSetup.create("other-otter", "678", "0.6.9", "{}", %{})
    assert Sessions.legacy_session_id("AB_c") == "s-ab-c"
  end

  test "slot passwords stay for a seed and are new for the next one" do
    counter = :counters.new(1, [])

    generate = fn ->
      :counters.add(counter, 1, 1)
      "pw#{:counters.get(counter, 1)}"
    end

    # No session of the seed: none, and none made
    assert SlotPasswords.ensure("pw-seed1", ["Alice-HK"], generate) == %{}
    assert Sessions.id_of("pw-seed1") == nil
    first = SlotPasswords.ensure("pw-seed1", ["Alice-HK", "Bob-Yacht"], generate, create: true)
    assert Map.keys(first) |> Enum.sort() == ["Alice-HK", "Bob-Yacht"]
    # Again (e.g. after a restart): the same passwords, only new slots get one
    again = SlotPasswords.ensure("pw-seed1", ["Alice-HK", "Bob-Yacht", "Carol-RoR2"], generate)
    assert again["Alice-HK"] == first["Alice-HK"]
    assert map_size(again) == 3
    assert again == SlotPasswords.passwords("pw-seed1")
    # Asked for at the same moment (the watcher and a player's page): one password each
    at_once =
      1..20
      |> Enum.map(fn n -> Task.async(fn -> SlotPasswords.ensure("pw-seed1", ["Dan-SM64"], fn -> "pw-#{n}" end) end) end)
      |> Enum.map(&Task.await(&1, 30_000))

    assert at_once |> Enum.map(& &1["Dan-SM64"]) |> Enum.uniq() |> length() == 1

    next = SlotPasswords.ensure("pw-seed2", ["Alice-HK"], generate, create: true)
    assert next["Alice-HK"] != first["Alice-HK"]
    assert SlotPasswords.passwords("unknown") == %{}
    # Renewed, locked
    assert SlotPasswords.renew("pw-seed1", "Alice-HK", "fresh")
    refute SlotPasswords.renew("pw-seed1", "Nobody", "fresh")
    assert SlotPasswords.passwords("pw-seed1")["Alice-HK"] == "fresh"
    :ok = SlotPasswords.set_locked("pw-seed1", ["Bob-Yacht", "Carol-RoR2"])
    assert SlotPasswords.locked("pw-seed1") == MapSet.new(["Bob-Yacht", "Carol-RoR2"])
    :ok = SlotPasswords.set_locked("pw-seed1", MapSet.new(["Bob-Yacht"]))
    assert SlotPasswords.locked("pw-seed1") == MapSet.new(["Bob-Yacht"])
  end

  test "a session's slots and their players come in one order, by name, whatever order they were stored in" do
    zoe = user("zoe")
    adam = user("Adam")
    mia = user("Mia")
    worlds = [{"Zed-HK", [zoe.id, adam.id]}, {"alpha-Yacht", [mia.id]}, {"Mid-DLC", [zoe.id, mia.id, adam.id]}]
    assert SessionSetup.create("sorted-heron", "seed-sorted", "0.6.8", "{}", worlds)

    for _round <- 1..3 do
      worlds = SessionSetup.of("seed-sorted").worlds
      assert worlds |> Map.keys() |> Enum.sort_by(&String.downcase/1) == ["alpha-Yacht", "Mid-DLC", "Zed-HK"]
      assert worlds["Mid-DLC"] == ["Adam", "Mia", "zoe"]
      assert worlds["Zed-HK"] == ["Adam", "zoe"]
    end

    assert SessionSetup.delete("seed-sorted")
  end

  test "every session's setup, time and finish state are read at once, each as read alone" do
    ada = user("Ada-all")
    ben = user("Ben-all")

    assert SessionSetup.create(
             "busy-otter",
             "seed-busy",
             "0.6.8",
             "{}",
             %{"Ada-HK" => [ada.id], "Couch" => [ada.id, ben.id]},
             now: at(0),
             hosted: ["Dig"],
             direct: ["Dig"],
             open: ["Couch"]
           )

    assert SessionRoles.add("busy-otter", ben.id, "manager", nil, "Ada")
    assert SessionSetup.create("calm-heron", "seed-calm", "0.6.8", "{}", %{"Ben-SM64" => [ben.id]}, now: at(60))
    :ok = SessionTime.started("seed-busy", at(0))
    :ok = SessionTime.stopped("seed-busy", at(30))
    :ok = SessionFinish.finish("seed-calm", "Ben", at(90))
    # A seed from before, without a setup of its own
    bare("all-12345")
    :ok = SessionTime.started("all-12345", at(0))

    all = SessionSetup.all()
    reads = SessionReads.all()
    assert Enum.map(reads, & &1.record) == Sessions.all()

    for seed <- ["seed-busy", "seed-calm", "all-12345"] do
      assert all[seed] == SessionSetup.of(seed), seed
      read = Enum.find(reads, &(&1.record.seed_name == seed))
      assert {read.setup, read.time, read.finish} == {all[seed], SessionTime.of(seed), SessionFinish.of(seed)}, seed
    end

    # Each session's rows stay its own
    assert all["seed-calm"].members == %{ben.id => "Ben-all"}
    assert Map.keys(all["seed-busy"].roles) == [ben.id]
    assert all["all-12345"].worlds == %{}
    busy = all["seed-busy"]
    assert {busy.hosted, busy.direct, busy.open} == {MapSet.new(["Dig"]), MapSet.new(["Dig"]), MapSet.new(["Couch"])}
  end

  test "an invited player is in a session without anything of their address, then by their name" do
    invited = Users.invite("john.smith@example.org")
    assert SessionSetup.create("quiet-heron", "seed-heron", "0.6.8", "{}", %{"John-HK" => [invited.id]})
    before = SessionSetup.of("seed-heron").worlds["John-HK"]
    assert before == ["Invited-" <> String.slice(invited.id, 0, 4)]
    refute Enum.any?(before, &(String.contains?(String.downcase(&1), "john") or String.contains?(&1, "@")))
    assert Users.sign_up(invited.id, "Johnny", "hash", "6m")
    assert SessionSetup.of("seed-heron").worlds["John-HK"] == ["Johnny"]
    assert SessionSetup.delete("seed-heron")
    assert SessionRows.invited_name(invited.id, "  ") == "Invited-" <> String.slice(invited.id, 0, 4)
  end

  test "a session shows the names of then, invited users by their suggested name until they sign up" do
    alice = user("Alice-then")
    gina = Users.invite("gina@example.org")
    expires = DateTime.add(DateTime.utc_now(), 7, :day)
    :ok = Invitations.create("token-gina", gina.id, "gina@example.org", "Gina", expires)
    assert SessionSetup.create("old-one", "then-111", "0.6.8", "{}", %{"Alice-HK" => [alice.id]})
    worlds = %{"Alice-HK" => [alice.id], "Gina-RoR2" => [gina.id]}
    assert SessionSetup.create("new-one", "then-222", "0.6.8", "{}", worlds)
    assert SessionSetup.of("then-222").members == %{alice.id => "Alice-then", gina.id => "Gina"}

    :ok = SessionFinish.finish("then-111", nil)
    :ok = Users.rename(alice.id, "Alicia")
    assert Users.sign_up(gina.id, "Georgina", "hash", "never")
    # The finished session keeps the name of then; the running one follows
    assert SessionSetup.of("then-111").members == %{alice.id => "Alice-then"}
    assert SessionSetup.of("then-222").members == %{alice.id => "Alicia", gina.id => "Georgina"}
    assert SessionSetup.of("then-222").worlds == %{"Alice-HK" => ["Alicia"], "Gina-RoR2" => ["Georgina"]}
  end

  test "a session's roles are one per person, with names that follow a rename and managed sessions counted" do
    lea = user("Lea")
    max = user("Max")
    assert SessionSetup.create("lea-one", "555", "0.6.8", "{}", %{"Max-HK" => [max.id]})
    assert SessionRoles.add("lea-one", lea.id, "manager", "Lea", "Lea")
    refute SessionRoles.add("lea-one", lea.id, "watcher", "Lea", "Lea")
    assert SessionRoles.add("lea-one", max.id, "support", "Max", "Lea")
    refute SessionRoles.add("no-such-one", max.id, "support", "Max", "Lea")
    roles = SessionSetup.of("555").roles
    assert Map.new(roles, fn {id, entry} -> {id, entry.role} end) == %{lea.id => "manager", max.id => "support"}
    assert SessionRoles.running_managed_by(lea.id) == 1

    :ok = Users.rename(lea.id, "Leandra")
    assert SessionSetup.of("555").roles[lea.id].name == "Leandra"
    # A watched (or supported) session postpones the automatic deletion like a played one
    :ok = Users.set_auto_delete(max.id, "2w")
    assert Users.activity_of(max.id).playing

    :ok = SessionFinish.finish("555", nil)
    assert SessionRoles.running_managed_by(lea.id) == 0
    assert SessionRoles.change("lea-one", max.id, "watcher")
    assert SessionSetup.of("555").roles[max.id].role == "watcher"
    assert SessionRoles.remove("lea-one", max.id)
    refute SessionRoles.remove("lea-one", max.id)
    refute SessionRoles.change("lea-one", max.id, "support")
  end

  test "the last Session-Manager keeps their part, also when two take each other's at once" do
    uma = user("Uma")
    vic = user("Vic")
    wes = user("Wes")
    assert SessionSetup.create("uma-one", "556", "0.6.8", "{}", %{})
    assert SessionRoles.add("uma-one", uma.id, "manager", "Uma", "Uma")
    assert SessionRoles.add("uma-one", vic.id, "manager", "Vic", "Uma")
    assert SessionRoles.add("uma-one", wes.id, "watcher", "Wes", "Uma")

    managers = fn ->
      for {id, %RoleEntry{role: "manager"}} <- SessionSetup.of("556").roles, do: id
    end

    # Each takes the other's part at the same moment: one of them stays
    both =
      [vic.id, uma.id]
      |> Enum.map(fn id -> Task.async(fn -> SessionRoles.leave("uma-one", id) end) end)
      |> Enum.map(&Task.await(&1, 30_000))

    assert MapSet.new(both) == MapSet.new([:done, :last_manager])
    assert [last] = managers.()
    assert SessionRoles.leave("uma-one", last, "support") == :last_manager
    # Anyone else's part changes or goes; one that isn't there is told so
    assert SessionRoles.leave("uma-one", wes.id, "support") == :done
    assert SessionSetup.of("556").roles[wes.id].role == "support"
    assert SessionRoles.leave("uma-one", wes.id, "support") == :done
    assert SessionRoles.leave("uma-one", wes.id) == :done
    assert SessionRoles.leave("uma-one", wes.id) == :none
    assert SessionRoles.leave("no-such-one", last) == :none
  end

  test "a session knows when its manager is kept out or gone" do
    nora = Users.create("Nora", "hash", DateTime.utc_now(), "nora@example.org")
    assert SessionSetup.create("nora-one", "777", "0.6.8", "{}", %{})
    assert SessionRoles.add("nora-one", nora.id, "manager", "Nora", "Nora")
    refute RoleEntry.unavailable?(SessionSetup.of("777").roles[nora.id])

    until = DateTime.add(DateTime.utc_now(), 86_400, :second)
    :ok = Users.block(nora.id, until, "Spam", "Admin")
    entry = SessionSetup.of("777").roles[nora.id]
    assert RoleEntry.unavailable?(entry)
    refute RoleEntry.unavailable?(entry, DateTime.add(until, 1, :second))
    :ok = Users.unblock(nora.id)
    refute RoleEntry.unavailable?(SessionSetup.of("777").roles[nora.id])

    # A deleted account's part says it is gone
    :ok = Users.delete(nora.id)
    assert SessionSetup.of("777").roles[nora.id].deleted
    assert RoleEntry.unavailable?(SessionSetup.of("777").roles[nora.id])
  end

  test "the sessions someone created count while they run" do
    ida = user("Ida")
    jo = user("Jo")
    assert SessionSetup.create("ida-one", "801", "0.6.8", "{}", %{}, created_by: ida.id)
    assert SessionSetup.create("ida-two", "802", "0.6.8", "{}", %{}, created_by: ida.id)
    assert SessionSetup.create("cli-seed", "803", "0.6.8", "{}", %{})
    # Jo manages one of Ida's: it still counts for Ida, who created it, and not for Jo
    assert SessionRoles.add("ida-one", jo.id, "manager", "Jo", "Ida")
    assert SessionSetup.running_created_by(ida.id) == 2
    assert SessionSetup.running_created_by(jo.id) == 0
    assert SessionSetup.running_created()[ida.id] == 2
    refute Map.has_key?(SessionSetup.running_created(), jo.id)
    assert SessionSetup.of("801").created_by == ida.id
    assert SessionSetup.of("803").created_by == nil
    # A finished one no longer counts; reopened it does again
    :ok = SessionFinish.finish("801", nil)
    assert SessionSetup.running_created_by(ida.id) == 1
    :ok = SessionFinish.reopen("801")
    assert SessionSetup.running_created_by(ida.id) == 2
  end

  test "a slot's players, hosting, its direct server and keeping running are changed in the setup" do
    kim = user("Kim")
    lou = user("Lou")
    assert SessionSetup.create("set-one", "set-1", "0.6.8", "{}", %{"Kim-HK" => [kim.id]}, hosted: ["Dig"])
    assert SessionSetup.set_slot_players("set-1", "Kim-HK", [kim.id, lou.id], false)
    assert SessionSetup.of("set-1").worlds["Kim-HK"] == ["Kim", "Lou"]
    assert SessionSetup.set_slot_players("set-1", "Kim-HK", [kim.id], true)
    setup = SessionSetup.of("set-1")
    assert {setup.worlds["Kim-HK"], setup.open} == {nil, MapSet.new(["Kim-HK"])}
    refute SessionSetup.set_slot_players("unknown", "Kim-HK", [], true)

    assert SessionSetup.set_direct("set-1", "Dig", true)
    refute SessionSetup.set_direct("set-1", "Kim-HK", true)
    assert SessionSetup.of("set-1").direct == MapSet.new(["Dig"])
    assert SessionSetup.set_hosted("set-1", "Dig", false)
    assert SessionSetup.of("set-1").hosted == MapSet.new()
    assert SessionSetup.set_hosted("set-1", "Dig", true)
    assert {SessionSetup.of("set-1").hosted, SessionSetup.of("set-1").direct} == {MapSet.new(["Dig"]), MapSet.new()}
    assert SessionSetup.set_keep_running("set-1", true)
    assert SessionSetup.of("set-1").keep_running
    refute SessionSetup.set_keep_running("unknown", true)
  end

  test "a share link is one per session, replaced by a new one and gone with its session" do
    a = String.duplicate("a", 64)
    b = String.duplicate("b", 64)
    c = String.duplicate("c", 64)
    assert SessionSetup.create("shared-one", "share-777", "0.6.8", "{}", %{})
    refute ShareLinks.replace("nothing-here", a, "Lea")
    assert ShareLinks.of("shared-one") == nil
    assert ShareLinks.replace("shared-one", a, "Lea", @t0)
    assert ShareLinks.of("shared-one") == %ShareLinkInfo{created_by: "Lea", created_at: @t0}
    assert ShareLinks.session_with(a) == "shared-one"
    assert ShareLinks.replace("shared-one", b, "Max")
    assert ShareLinks.session_with(a) == nil
    assert ShareLinks.of("shared-one").created_by == "Max"
    assert ShareLinks.remove("shared-one")
    refute ShareLinks.remove("shared-one")
    assert ShareLinks.session_with(b) == nil

    assert ShareLinks.replace("shared-one", c, "Lea")
    assert SessionSetup.delete("share-777")
    assert ShareLinks.session_with(c) == nil
  end

  test "the tracker reads a session's events in order, in batches, and deletes them" do
    set_up_sessions(["eventful-elk"])
    :ok = SessionEvents.append("eventful-elk", 1, :start)
    :ok = SessionEvents.append("eventful-elk", 2, :packet, String.duplicate("x", 100))
    :ok = SessionEvents.append("eventful-elk", 3, :packet, String.duplicate("y", 100))
    :ok = SessionEvents.append("eventful-elk", 4, "cheat", ~s({"by":"Ada"}))

    all = SessionEvents.read_after("eventful-elk", 0)
    assert Enum.map(all, &{&1.at_ms, &1.kind}) == [{1, "start"}, {2, "packet"}, {3, "packet"}, {4, "cheat"}]
    [first | _rest] = all
    assert Enum.map(SessionEvents.read_after("eventful-elk", first.id, 2), & &1.at_ms) == [2, 3]
    # About so many bytes of packets, at least one event however large
    assert Enum.map(SessionEvents.read_after("eventful-elk", first.id, 10, 150), & &1.at_ms) == [2, 3]
    assert Enum.map(SessionEvents.read_after("eventful-elk", first.id, 10, 1), & &1.at_ms) == [2]
    :ok = SessionEvents.delete("eventful-elk")
    assert SessionEvents.read_after("eventful-elk", 0) == []
  end

  test "a session's event waits for the one before it to be committed, so a reader misses none" do
    set_up_sessions(["queued-quail", "other-quail"])
    test = self()

    first =
      Task.async(fn ->
        Database.transaction(fn ->
          :ok = SessionEvents.append("queued-quail", 1, :packet)
          send(test, :taken)
          receive do: (:commit -> :ok)
        end)
      end)

    assert_receive :taken, 5_000
    second = Task.async(fn -> SessionEvents.append("queued-quail", 2, :cheat) end)
    # Its number isn't taken yet, nothing is to be read; another session's writer doesn't wait
    assert Task.yield(second, 300) == nil
    assert SessionEvents.read_after("queued-quail", 0) == []
    assert SessionEvents.append("other-quail", 1, :start) == :ok
    send(first.pid, :commit)
    assert [Task.await(first), Task.await(second)] == [:ok, :ok]
    assert [%{id: a, at_ms: 1}, %{id: b, at_ms: 2}] = SessionEvents.read_after("queued-quail", 0)
    assert a < b
  end
end
