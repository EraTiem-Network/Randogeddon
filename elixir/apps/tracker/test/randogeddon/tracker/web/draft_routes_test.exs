defmodule Randogeddon.Tracker.Web.DraftRoutesTest do
  # Sessions put together by their players, through the real endpoint against a real PostgreSQL (without
  # TEST_DATABASE_URL left out) and a made-up gateway: who sees and changes what, locking in, and the session made
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.Invitations
  alias Randogeddon.Core.Stores.SessionDrafts
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Tracker.Accounts.Tokens
  alias Randogeddon.Tracker.Sessions.Creations
  alias Randogeddon.Tracker.Test.FakeGateway
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :capture_log

  setup_all do: SessionHarness.start_database("tracker_drafts")

  setup do
    Database.transaction(fn -> Database.rows("DELETE FROM session_drafts") end)
    s = SessionCast.start()
    id = "party-#{s.n}"
    Map.merge(s, %{draft: id, at: "/api/drafts/#{id}"})
  end

  # Piet starts it and plays too, Paul is added and confirms it
  defp start(s, visibility \\ "games", more \\ %{}) do
    body = Map.merge(%{"id" => s.draft, "visibility" => visibility}, more)
    assert %{status: 201} = request(:post, "/api/drafts", as: s.piet, json: body)
    assert add(s, :paul).status == 204
    assert confirm(s, :paul).status == 204
  end

  defp confirm(s, who), do: person(s, who, who, %{"confirmed" => true})

  defp add(s, who, role \\ "player"),
    do: request(:post, "#{s.at}/people", as: s.piet, json: %{"userId" => s.users[who].id, "role" => role})

  defp slot(s, as, name, game \\ "Celeste", more \\ %{}) do
    yaml = "name: #{name}\ngame: #{game}\n"
    request(:post, "#{s.at}/slots", as: s[as], json: Map.merge(%{"yaml" => yaml, "fileName" => "#{name}.yaml"}, more))
  end

  defp person(s, as, who, change),
    do: request(:put, "#{s.at}/people/#{s.users[who].id}", as: s[as], json: change)

  defp ready(s, who, as \\ nil), do: person(s, as || who, who, %{"ready" => true})
  defp view(s, who), do: json(request(:get, s.at, as: s[who]))

  defp seen(s, as, who) do
    id = s.users[who].id
    Enum.find(view(s, as)["people"], &(&1["id"] == id))
  end

  defp generate(s, as, more \\ %{}) do
    revision = SessionDrafts.of(s.draft).revision
    request(:post, "#{s.at}/generate", as: s[as], json: Map.merge(%{"revision" => revision, "worlds" => []}, more))
  end

  defp ended(id, user, tries \\ 200) do
    case Creations.creation(id, user) do
      %{state: :running} when tries > 0 ->
        :ok = Process.sleep(50)
        ended(id, user, tries - 1)

      creation ->
        creation
    end
  end

  test "who takes part sees it, nobody else; an Administrator every one", s do
    start(s)

    assert [%{"id" => id, "manager" => true, "players" => 2, "playersReady" => 0}] =
             json(request(:get, "/api/drafts", as: s.piet))

    assert id == s.draft
    assert [%{"manager" => false}] = json(request(:get, "/api/drafts", as: s.paul))
    assert json(request(:get, "/api/drafts", as: s.olga)) == []
    assert [%{"manager" => true}] = json(request(:get, "/api/drafts", as: s.ada))
    assert told(request(:get, s.at, as: s.olga)) == {403, "NOT_PART"}
    assert told(request(:get, s.at)) == {401, "NOT_LOGGED_IN"}
    assert told(request(:get, "/api/drafts/none-here", as: s.piet)) == {404, "NO_SESSION"}
    assert view(s, :ada)["manager"]
    refute view(s, :paul)["manager"]
  end

  test "its ID is the session's: taken for any other", s do
    start(s)
    assert told(request(:get, "/api/sessions/new/id?id=#{s.draft}", as: s.mara)) == {409, "ID_TAKEN"}
    again = %{"id" => s.draft, "visibility" => "all"}
    assert told(request(:post, "/api/drafts", as: s.mara, json: again)) == {409, "ID_TAKEN"}
    taken = %{"id" => s.id, "visibility" => "all"}
    assert told(request(:post, "/api/drafts", as: s.mara, json: taken)) == {409, "ID_TAKEN"}
    assert request(:post, "/api/drafts", as: s.mara, json: %{again | "visibility" => "some"}).status == 400
  end

  test "someone starts only so many, and none where only Administrators create", s do
    for n <- 1..5 do
      body = %{"id" => "party-#{s.n}-#{n}", "visibility" => "all"}
      assert request(:post, "/api/drafts", as: s.piet, json: body).status == 201
    end

    more = %{"id" => s.draft, "visibility" => "all"}
    assert told(request(:post, "/api/drafts", as: s.piet, json: more)) == {409, "TOO_MANY_DRAFTS"}
    :ok = Users.set_session_limit(s.users.paul.id, 0)
    assert told(request(:post, "/api/drafts", as: s.paul, json: more)) == {403, "ONLY_ADMINISTRATORS_CREATE"}
  end

  test "what the players see of each other's slots is as it was started", s do
    for {visibility, sight} <- [{"all", :all}, {"games", :game}, {"ready", :none}] do
      s = %{s | draft: "party-#{s.n}-#{visibility}", at: "/api/drafts/party-#{s.n}-#{visibility}"}
      start(s, visibility)
      assert slot(s, :piet, "Piet-C").status == 201

      # Its owner, and who manages it, see everything
      for who <- [:piet, :ada], do: assert([%{"yaml" => "name: Piet-C" <> _rest}] = seen(s, who, :piet)["slots"])

      case sight do
        :all -> assert [%{"name" => "Piet-C", "yaml" => _yaml}] = seen(s, :paul, :piet)["slots"]
        :game -> assert [%{"name" => "Piet-C"}] = seen(s, :paul, :piet)["slots"]
        :none -> refute Map.has_key?(seen(s, :paul, :piet), "slots")
      end

      if sight == :game do
        [slot] = seen(s, :paul, :piet)["slots"]
        assert Enum.sort(Map.keys(slot)) == ["game", "id", "name"]
      end

      refute Map.has_key?(view(s, :paul), "settings")
    end
  end

  test "asked again, it answers only when something changed", s do
    start(s)
    state = view(s, :paul)["state"]
    assert request(:get, "#{s.at}?seen=#{state}", as: s.paul).status == 204
    assert slot(s, :piet, "Piet-C").status == 201
    assert request(:get, "#{s.at}?seen=#{state}", as: s.paul).status == 200
  end

  test "each changes their own slots, a manager everyone's", s do
    start(s)
    assert slot(s, :paul, "Paul-C").status == 201
    assert told(slot(s, :paul, "Paul-D")) == {409, "DRAFT_SLOTS_EACH"}
    # Case aside, each name once; one slot a YAML, and one that is a player's
    assert told(slot(s, :piet, "paul-c")) == {409, "DRAFT_SLOT_NAME"}
    two = %{"yaml" => "name: A\ngame: Celeste\n---\nname: B\ngame: Celeste\n"}
    assert told(slot(s, :piet, "x", "Celeste", two)) == {400, "DRAFT_ONE_SLOT"}
    assert told(slot(s, :piet, "x", "Celeste", %{"yaml" => "hello"})) == {400, "YAML_NOT_PLAYER"}
    assert told(slot(s, :piet, "Lo", "Lockageddon")) == {400, "YAML_WORLD_LOCKS"}
    assert request(:post, "#{s.at}/slots", as: s.piet, json: %{"yaml" => 1}).status == 400

    [%{"id" => id}] = seen(s, :paul, :paul)["slots"]
    form = %{"form" => %{"name" => "Paul-HK", "game" => "Hollow Knight", "options" => %{"goal" => "any"}}}
    assert told(request(:put, "#{s.at}/slots/#{id}", as: s.olga, json: form)) == {403, "NOT_PART"}
    assert request(:put, "#{s.at}/slots/#{id}", as: s.paul, json: form).status == 204

    assert [%{"name" => "Paul-HK", "game" => "Hollow Knight", "form" => kept, "yaml" => yaml}] =
             seen(s, :paul, :paul)["slots"]

    assert kept == form["form"]
    assert yaml =~ ~s("goal": "any")

    # Locked in, it is changed by its owner only once unlocked; by a manager, who unlocks it with that
    assert ready(s, :paul).status == 204
    assert told(request(:delete, "#{s.at}/slots/#{id}", as: s.paul)) == {409, "DRAFT_READY"}
    assert request(:put, "#{s.at}/slots/#{id}", as: s.piet, json: form).status == 204
    refute seen(s, :paul, :paul)["ready"]

    # A manager adds more for anyone; nobody else for another
    for_paul = %{"owner" => s.users.paul.id}
    assert slot(s, :piet, "Paul-2", "Celeste", for_paul).status == 201
    assert told(slot(s, :paul, "Piet-2", "Celeste", %{"owner" => s.users.piet.id})) == {403, "ONLY_ROLES"}
    assert request(:put, s.at, as: s.piet, json: %{"slotsEach" => 3}).status == 204
    assert slot(s, :paul, "Paul-3").status == 201
    assert told(request(:put, s.at, as: s.piet, json: %{"slotsEach" => 0})) == {400, "DRAFT_SLOTS_EACH_RANGE"}
    assert told(request(:put, s.at, as: s.paul, json: %{"slotsEach" => 9})) == {403, "ONLY_ROLES"}
    assert request(:delete, "#{s.at}/slots/#{id}", as: s.paul).status == 204
    assert told(request(:delete, "#{s.at}/slots/#{id}", as: s.paul)) == {404, "DRAFT_CHANGED"}
  end

  test "its people: added, made a manager, without slots, gone; one manager stays", s do
    start(s)
    assert told(add(s, :paul)) == {409, "HAS_PART"}

    wim = %{"userId" => s.users.wim.id, "role" => "player"}
    assert told(request(:post, "#{s.at}/people", as: s.paul, json: wim)) == {403, "ONLY_ROLES"}

    names = for %{"name" => name} <- json(request(:get, "#{s.at}/choices", as: s.piet)), do: name
    assert s.users.wim.name in names and s.users.paul.name not in names
    assert json(request(:get, "#{s.at}/choices", as: s.paul)) == []

    assert told(person(s, :piet, :piet, %{"role" => "player"})) == {409, "KEEP_MANAGER"}
    assert told(request(:delete, "#{s.at}/people/#{s.users.piet.id}", as: s.piet)) == {409, "KEEP_MANAGER"}
    assert told(person(s, :paul, :paul, %{"role" => "manager"})) == {403, "ONLY_ROLES"}
    assert told(person(s, :piet, :wim, %{"ready" => true})) == {404, "NO_PART"}
    assert told(ready(s, :paul)) == {409, "DRAFT_NO_SLOTS"}

    # Piet only manages: his slot goes
    assert slot(s, :piet, "Piet-C").status == 201
    assert person(s, :piet, :piet, %{"plays" => false}).status == 204
    assert %{"plays" => false, "slots" => []} = seen(s, :piet, :piet)
    # A player always plays
    assert person(s, :piet, :paul, %{"plays" => false}).status == 204
    assert seen(s, :piet, :paul)["plays"]

    assert person(s, :piet, :paul, %{"role" => "manager"}).status == 204
    assert request(:delete, "#{s.at}/people/#{s.users.piet.id}", as: s.piet).status == 204
    assert told(request(:get, s.at, as: s.piet)) == {403, "NOT_PART"}
    assert request(:delete, s.at, as: s.paul).status == 204
    assert told(request(:get, s.at, as: s.paul)) == {404, "NO_SESSION"}
  end

  test "its settings are kept for its managers", s do
    start(s)
    settings = %{"locksOn" => true, "options" => %{"hintCost" => 5}}
    assert told(request(:put, "#{s.at}/settings", as: s.paul, json: settings)) == {403, "ONLY_ROLES"}
    revision = view(s, :piet)["revision"]
    assert request(:put, "#{s.at}/settings", as: s.piet, json: settings).status == 204
    assert %{"settings" => ^settings, "revision" => ^revision} = view(s, :piet)
  end

  test "once everyone is ready its session is made, with its managers; the draft is gone", s do
    start(s)
    assert add(s, :wim, "manager").status == 204
    assert slot(s, :piet, "Piet-C").status == 201
    assert told(generate(s, :piet)) == {409, "DRAFT_NOT_CONFIRMED"}
    assert confirm(s, :wim).status == 204
    form = %{"name" => "Paul-HK", "game" => "Hollow Knight", "options" => %{}}
    assert slot(s, :paul, "x", "x", %{"form" => form, "yaml" => nil}).status == 201
    assert told(generate(s, :paul)) == {403, "ONLY_ROLES"}
    assert ready(s, :paul).status == 204
    assert told(generate(s, :piet)) == {409, "DRAFT_NOT_READY"}
    # Said for him by another manager
    assert ready(s, :piet, :wim).status == 204
    assert told(generate(s, :piet, %{"revision" => 0})) == {409, "DRAFT_CHANGED"}

    :ok = FakeGateway.hold(s.gateway, s.draft)
    worlds = [%{"name" => "Piet-C", "locked" => true, "userIds" => [s.users.olga.id]}]
    assert generate(s, :piet, %{"worlds" => worlds, "options" => %{"hintCost" => 7}}).status == 202
    id = s.draft
    assert_receive {:generating, ^id}, 5_000

    # Nothing changes while it generates
    assert view(s, :paul)["generating"]
    assert told(person(s, :paul, :paul, %{"ready" => false})) == {409, "DRAFT_GENERATING"}
    assert told(request(:delete, s.at, as: s.piet)) == {409, "DRAFT_GENERATING"}
    :ok = FakeGateway.release(s.gateway, id)
    assert %{state: :done, error: nil} = ended(id, s.users.piet)

    path = "/internal/sessions/#{id}/generate"
    [body] = for {"POST", ^path, body} <- FakeGateway.calls(s.gateway), do: JSON.decode!(body)
    assert Enum.map(body["yamls"], & &1["fileName"]) == ["1-Piet-C.yaml", "2-Paul-HK.yaml"]
    assert body["locked"] == ["Piet-C"]

    setup = SessionSetup.of("seed-#{id}")
    assert setup.worlds == %{"Piet-C" => [s.users.piet.name], "Paul-HK" => [s.users.paul.name]}
    managers = for {user, %{role: "manager"}} <- setup.roles, do: user
    assert Enum.sort(managers) == Enum.sort([s.users.piet.id, s.users.wim.id])
    assert SessionDrafts.of(id) == nil
  end

  test "one that fails leaves the draft as it was", s do
    start(s)
    assert request(:delete, "#{s.at}/people/#{s.users.paul.id}", as: s.paul).status == 204
    assert slot(s, :piet, "Piet-C").status == 201
    assert ready(s, :piet).status == 204
    :ok = FakeGateway.give(s.gateway, s.draft, %{"log" => ["Exception: no seed"]})
    assert generate(s, :piet).status == 202
    assert %{state: :failed} = ended(s.draft, s.users.piet)
    assert %{"generating" => false, "people" => [%{"ready" => true}]} = view(s, :piet)
  end

  test "who is added confirms it first, or declines", s do
    start(s)
    assert slot(s, :piet, "Piet-C").status == 201
    assert add(s, :wim, "manager").status == 204
    assert [%{"confirmed" => false, "manager" => false}] = json(request(:get, "/api/drafts", as: s.wim))
    assert %{"confirmed" => false, "addedBy" => by} = seen(s, :wim, :wim)
    assert by == s.users.piet.name

    # Nothing of the others' slots, no manager's rights, no slots and no ready yet; nobody confirms for them
    refute Map.has_key?(seen(s, :wim, :piet), "slots")
    refute view(s, :wim)["manager"]
    assert told(request(:put, s.at, as: s.wim, json: %{"slotsEach" => 3})) == {403, "ONLY_ROLES"}
    assert told(slot(s, :wim, "Wim-C")) == {409, "DRAFT_NOT_CONFIRMED"}
    assert told(person(s, :piet, :wim, %{"confirmed" => true})) == {403, "NOT_POSSIBLE"}
    assert request(:put, "#{s.at}/people/#{s.users.wim.id}", as: s.wim, json: %{"confirmed" => false}).status == 400
    # A manager prepares a slot for them, and can't say them ready with it
    assert slot(s, :piet, "Wim-C", "Celeste", %{"owner" => s.users.wim.id}).status == 201
    assert told(ready(s, :wim, :piet)) == {409, "DRAFT_NOT_CONFIRMED"}
    # The only manager for sure stays
    assert told(request(:delete, "#{s.at}/people/#{s.users.piet.id}", as: s.piet)) == {409, "KEEP_MANAGER"}

    assert request(:delete, "#{s.at}/people/#{s.users.wim.id}", as: s.wim).status == 204
    assert view(s, :piet)["declined"] == [s.users.wim.name]
    refute Map.has_key?(view(s, :paul), "declined")
    assert told(request(:get, s.at, as: s.wim)) == {403, "NOT_PART"}

    # Asked again, they agree
    assert add(s, :wim).status == 204
    assert view(s, :piet)["declined"] == []
    assert confirm(s, :wim).status == 204
    assert [%{"confirmed" => true}] = json(request(:get, "/api/drafts", as: s.wim))
    assert [%{"name" => "Piet-C"}] = seen(s, :wim, :piet)["slots"]
    # Leaving later is no declining
    assert request(:delete, "#{s.at}/people/#{s.users.wim.id}", as: s.wim).status == 204
    assert view(s, :piet)["declined"] == []
  end

  test "who is invited agrees with their sign-up, or their account goes", s do
    start(s)

    invited =
      for who <- ["nia", "noor"] do
        account = Users.invite("#{who}#{s.n}@example.org")
        token = "token-#{who}-#{s.n}"
        expires = DateTime.add(DateTime.utc_now(), 3600)
        :ok = Invitations.create(Tokens.token_hash(token), account.id, "#{who}#{s.n}@example.org", nil, expires)
        add = fn draft -> SessionDrafts.add_person(draft, account.id, "player", true, s.users.piet.id) end
        true = SessionDrafts.change(s.draft, add)
        {account.id, token}
      end

    [{nia, agrees}, {noor, declines}] = invited
    asked = [%{"id" => s.draft, "by" => s.users.piet.name}]
    for {_id, token} <- invited, do: assert(json(request(:get, "/api/invitations/#{token}"))["sessions"] == asked)

    signup = %{"token" => agrees, "name" => "Nia#{s.n}", "password" => SessionHarness.password()}
    assert request(:post, "/api/signup", json: Map.put(signup, "sessions", [s.draft])).status == 204
    assert %{confirmed: true, invited: false} = Enum.find(SessionDrafts.of(s.draft).people, &(&1.id == nia))

    assert request(:delete, "/api/invitations/#{declines}").status == 204
    assert Users.account(noor) == nil
    draft = SessionDrafts.of(s.draft)
    refute Enum.any?(draft.people, &(&1.id == noor))
    assert ["Invited-" <> _id] = draft.declined
  end

  test "a deleted account is out of it, with its slots", s do
    start(s)
    assert slot(s, :paul, "Paul-C").status == 201
    :ok = Users.delete(s.users.paul.id)
    assert [%{"role" => "manager"}] = view(s, :piet)["people"]
    assert SessionDrafts.of(s.draft).slots == []
  end
end
