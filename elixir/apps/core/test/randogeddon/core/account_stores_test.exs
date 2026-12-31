defmodule Randogeddon.Core.AccountStoresTest do
  # The accounts' stores against a real PostgreSQL (without TEST_DATABASE_URL left out), connected as the tables' owner
  # (the tracker's login: the gateway's role reads nothing of the accounts). What the tests read of the sessions is read
  # with SQL
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.DatabaseConfig
  alias Randogeddon.Core.DatabaseError
  alias Randogeddon.Core.Repo
  alias Randogeddon.Core.Stores.Avatars
  alias Randogeddon.Core.Stores.EmailChanges
  alias Randogeddon.Core.Stores.Invitations
  alias Randogeddon.Core.Stores.LoginLinks
  alias Randogeddon.Core.Stores.LoginSessions
  alias Randogeddon.Core.Stores.PasswordResets
  alias Randogeddon.Core.Stores.SessionSetup
  alias Randogeddon.Core.Stores.TwoFactor
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.Stores.Users.Block
  alias Randogeddon.Core.Stores.Users.User
  alias Randogeddon.Core.TestDatabase

  @moduletag :database

  setup_all do
    if TestDatabase.url() == "" do
      :ok
    else
      name = TestDatabase.create_empty("accounts")
      on_exit(fn -> TestDatabase.drop_database(name) end)
      :ok = TestDatabase.apply_migrations(name)
      {:ok, connect} = DatabaseConfig.connect(TestDatabase.owner_config(name))
      Repo.put_connect_options(Database.repo_options(connect, 2))
      start_supervised!(Repo)
      {:ok, owner} = Postgrex.start_link(TestDatabase.superuser_options(name))
      %{owner: owner}
    end
  end

  defp now, do: DateTime.utc_now()
  defp later(seconds), do: DateTime.add(now(), seconds, :second)

  # A running session `public_id` of `seed` with `worlds` (slot => user IDs), as the tracker makes one; its internal ID
  defp add_session(owner, public_id, seed, worlds) do
    id = Ecto.UUID.bingenerate()

    Postgrex.query!(
      owner,
      "INSERT INTO sessions (id, public_id, seed_name, created_at) VALUES ($1, $2, $3, $4)",
      [id, public_id, seed, NaiveDateTime.utc_now()]
    )

    for {slot, users} <- worlds, user <- users do
      Postgrex.query!(
        owner,
        "INSERT INTO session_worlds (session_id, slot_name, user_id, user_name) " <>
          "SELECT $1, $2, u.id, u.name FROM users u WHERE u.id = $3",
        [id, slot, dump(user)]
      )
    end

    id
  end

  defp finish(owner, seed, at) do
    statement = "UPDATE sessions SET finished_at = $2 WHERE seed_name = $1"
    Postgrex.query!(owner, statement, [seed, DateTime.to_naive(at)])
  end

  # Whether the user's row is there at all (a deleted account's stays while a session names it)
  defp row?(owner, id) do
    %{rows: [[count]]} = Postgrex.query!(owner, "SELECT count(*) FROM users WHERE id = $1", [dump(id)])
    count == 1
  end

  # The names a session's worlds show (slot => names), as the session's setup reads them
  defp world_names(owner, seed) do
    %{rows: rows} =
      Postgrex.query!(
        owner,
        "SELECT w.slot_name, w.user_name FROM session_worlds w JOIN sessions s ON s.id = w.session_id " <>
          "WHERE s.seed_name = $1 ORDER BY 1, 2",
        [seed]
      )

    Enum.group_by(rows, fn [slot, _name] -> slot end, fn [_slot, name] -> name end)
  end

  defp dump(id) do
    {:ok, raw} = Ecto.UUID.dump(id)
    raw
  end

  defp millis(%DateTime{} = at), do: DateTime.truncate(at, :millisecond)

  test "names are unique without regard to case" do
    alice = Users.create("Alice", "hash")
    assert Users.find_active_by_name("aLiCe").id == alice.id
    assert_raise DatabaseError, fn -> Users.create("alice", "other") end
    assert "Alice" in Enum.map(Users.active(), & &1.name)
  end

  test "users are no admins until granted" do
    dave = Users.create("Dave", "hash")
    assert Users.find_active_by_name("dave").administrator == false
    :ok = Users.set_admin(dave.id, true)
    assert Users.find_active(dave.id).administrator == true
    :ok = Users.set_admin(dave.id, false)
    assert Users.find_active(dave.id).administrator == false
  end

  test "a new password ends the user's logins" do
    bob = Users.create("Bob", "old")
    :ok = LoginSessions.create("token-bob", bob.id, later(86_400))
    assert LoginSessions.user_of("token-bob") == bob.id

    :ok = Users.set_password(bob.id, "new")
    assert LoginSessions.user_of("token-bob") == nil
    assert Users.find_active(bob.id).password_hash == "new"
  end

  test "expired logins are not accepted and get cleaned up" do
    carol = Users.create("Carol", "hash")
    at = now()
    :ok = LoginSessions.create("old-carol", carol.id, DateTime.add(at, -1, :second))
    :ok = LoginSessions.create("fresh-carol", carol.id, DateTime.add(at, 3600, :second))

    assert LoginSessions.user_of("old-carol", at) == nil
    assert LoginSessions.user_of("fresh-carol", at) == carol.id
    assert LoginSessions.delete_expired(at) >= 1
    assert LoginSessions.user_of("fresh-carol", at) == carol.id
  end

  test "an invited player is in a session by their name once they sign up", %{owner: owner} do
    invited = Users.invite("john.smith@example.org")
    add_session(owner, "quiet-heron", "seed-heron", %{"John-HK" => [invited.id]})
    assert Users.sign_up(invited.id, "Johnny", "hash", "6m")
    assert world_names(owner, "seed-heron") == %{"John-HK" => ["Johnny"]}
  end

  test "an invited user can't log in until they sign up, then by name or address" do
    invited = Users.invite("Erin@example.org")
    assert Users.find_login("erin@example.org") == nil
    refute Enum.any?(Users.active(), &(&1.id == invited.id))
    assert Enum.find(Users.accounts(), &(&1.id == invited.id)).name == nil
    # One account per address, without regard to case
    assert_raise DatabaseError, fn -> Users.invite("erin@example.org") end

    assert Users.sign_up(invited.id, "Erin", "hash", "6m")
    assert Users.find_login("ERIN@example.org").id == invited.id
    assert Users.find_login("erin").id == invited.id
    assert Users.find_active(invited.id).auto_delete == "6m"
    # A link works once
    assert Users.sign_up(invited.id, "Erin2", "hash", "never") == false
  end

  test "a new invitation replaces the old one, and a link is used once" do
    frank = Users.invite("frank@example.org")
    expires = later(7 * 86_400)
    :ok = Invitations.create("frank-first", frank.id, "frank@example.org", "Frank", expires)
    :ok = Invitations.create("frank-second", frank.id, "frank@example.org", "Frank", expires)
    assert Invitations.find("frank-first") == nil
    assert Invitations.of(frank.id).suggested_name == "Frank"
    # All of them at once, one per user
    assert Map.fetch!(Invitations.all(), frank.id) == Invitations.of(frank.id)
    assert Invitations.mark_used("frank-second")
    assert Invitations.mark_used("frank-second") == false
    assert Invitations.find("frank-second").used_at != nil
  end

  test "a password reset link works once and until it runs out, a new one replaces it, and using it ends the logins" do
    iva = Users.create("Iva", "old", now(), "iva@example.org")
    jon = Users.create("Jon", "old", now(), "jon@example.org")
    at = now()
    expires = DateTime.add(at, 15 * 60, :second)
    :ok = LoginSessions.create("iva-login", iva.id, DateTime.add(at, 86_400, :second))
    :ok = LoginSessions.create("jon-login", jon.id, DateTime.add(at, 86_400, :second))
    :ok = PasswordResets.create("iva-first", iva.id, expires, at)
    :ok = PasswordResets.create("iva-second", iva.id, expires, at)
    :ok = PasswordResets.create("jons", jon.id, expires, at)
    assert PasswordResets.find("iva-first", at) == nil
    assert PasswordResets.find("iva-second", at) == iva.id
    # Not after it ran out
    assert PasswordResets.find("iva-second", expires) == nil
    assert PasswordResets.use_link("iva-second", "new", expires) == nil
    assert Users.find_active(iva.id).password_hash == "old"

    assert PasswordResets.use_link("iva-second", "new", at) == iva.id
    assert Users.find_active(iva.id).password_hash == "new"
    assert LoginSessions.user_of("iva-login") == nil
    # Once
    assert PasswordResets.use_link("iva-second", "newer", at) == nil
    assert Users.find_active(iva.id).password_hash == "new"
    # Another account's link and logins stay
    assert LoginSessions.user_of("jon-login") == jon.id
    assert PasswordResets.find("jons", at) == jon.id
    # A new address takes its link away, and so does a deletion
    :ok = PasswordResets.create("iva-again", iva.id, expires, at)
    :ok = Users.set_email(iva.id, "iva@example.com")
    assert PasswordResets.find("iva-again", at) == nil
    :ok = Users.delete(jon.id)
    assert PasswordResets.use_link("jons", "new", at) == nil
    # The ones that ran out go
    :ok = PasswordResets.create("iva-kept", iva.id, expires, at)
    assert PasswordResets.delete_expired(at) == 0
    assert PasswordResets.delete_expired(DateTime.add(expires, 1, :second)) >= 1
    assert PasswordResets.find("iva-kept", at) == nil
  end

  test "a sign-up uses its link in the same transaction, and one whose name was taken leaves the link as it was" do
    _quinn = Users.create("Quinn", "hash")
    rae = Users.invite("rae@example.org")
    expires = later(7 * 86_400)
    :ok = Invitations.create("rae-link", rae.id, "rae@example.org", nil, expires)
    # The name went to someone else a moment before: the link still works, the retry with another name signs up
    assert Users.sign_up_invited("rae-link", rae.id, "quinn", "hash", "never") == :name_taken
    assert Invitations.find("rae-link").used_at == nil
    assert Users.find_active(rae.id) == nil
    assert Users.sign_up_invited("rae-link", rae.id, "Rae", "hash", "6m") == :done
    assert Users.find_active(rae.id).name == "Rae"
    assert Users.sign_up_invited("rae-link", rae.id, "Rae2", "hash", "never") == :link_used
    # A new link of an account that signed up meanwhile
    :ok = Invitations.create("rae-again", rae.id, "rae@example.org", nil, expires)
    assert Users.sign_up_invited("rae-again", rae.id, "Rae3", "hash", "never") == :signed_up_already
    assert Users.find_active(rae.id).name == "Rae"
  end

  test "one account's activity is read alone, as in the list of all", %{owner: owner} do
    sol = Users.create("Sol", "hash")
    tia = Users.create("Tia", "hash")
    :ok = Users.set_auto_delete(sol.id, "3m")
    :ok = Users.set_auto_delete(tia.id, "1y")
    add_session(owner, "sol-one", "seed-sol", %{"Sol-HK" => [sol.id]})
    assert Enum.find(Users.activity(), &(&1.user.id == sol.id)) == Users.activity_of(sol.id)
    assert Users.activity_of(sol.id).playing == true
    assert Users.activity_of(tia.id).playing == false
    # "never" has none to count
    :ok = Users.set_auto_delete(tia.id, "never")
    assert Users.activity_of(tia.id) == nil
  end

  test "the other logins of an account end, one kept and the others' left" do
    uma = Users.create("Uma", "hash")
    vic = Users.create("Vic", "hash")
    expires = later(86_400)
    :ok = LoginSessions.create("uma-1", uma.id, expires)
    :ok = LoginSessions.create("uma-2", uma.id, expires, method: "link")
    :ok = LoginSessions.create("uma-key", uma.id, expires, method: "bridge")
    :ok = LoginSessions.create("vic-1", vic.id, expires)
    assert LoginSessions.delete_others(uma.id, ["password", "link"], "uma-1") == 1
    assert LoginSessions.user_of("uma-1") == uma.id
    assert LoginSessions.user_of("uma-2") == nil
    assert LoginSessions.delete_others(uma.id, ["password", "link"]) == 1
    assert LoginSessions.user_of("uma-1") == nil
    # A method not named stays, and so do another account's logins
    assert LoginSessions.user_of("uma-key") == uma.id
    assert LoginSessions.user_of("vic-1") == vic.id
  end

  test "a session shows the names of then: a rename follows the running ones only", %{owner: owner} do
    alba = Users.create("Alba", "hash")
    add_session(owner, "alba-old", "seed-alba-old", %{"Alba-HK" => [alba.id]})
    add_session(owner, "alba-new", "seed-alba-new", %{"Alba-HK" => [alba.id]})
    finish(owner, "seed-alba-old", now())
    :ok = Users.rename(alba.id, "Albania")
    assert world_names(owner, "seed-alba-old") == %{"Alba-HK" => ["Alba"]}
    assert world_names(owner, "seed-alba-new") == %{"Alba-HK" => ["Albania"]}
  end

  test "deleting an account clears it, frees its name and address, and the sessions keep its name", %{owner: owner} do
    hank = Users.create("Hank", "hash", now(), "hank@example.org")
    :ok = LoginSessions.create("token-hank", hank.id, later(86_400))
    add_session(owner, "hanks", "seed-hank", %{"Hank-HK" => [hank.id]})

    :ok = Users.delete(hank.id)
    assert Users.find_login("hank") == nil
    assert LoginSessions.user_of("token-hank") == nil
    assert Users.account(hank.id) == nil
    assert world_names(owner, "seed-hank") == %{"Hank-HK" => ["Hank"]}
    # The row stays for the session; one no session named goes for good
    assert row?(owner, hank.id)
    lone = Users.create("Lone", "hash")
    :ok = Users.delete(lone.id)
    refute row?(owner, lone.id)
    # The name and the address are free again
    assert %User{} = Users.create("Hank", "hash", now(), "hank@example.org")
  end

  test "an avatar is one per account, goes with it, and isn't kept for one blocked or gone", %{owner: owner} do
    rosa = Users.create("Rosa", "hash")
    add_session(owner, "rosas", "seed-rosa", %{"Rosa-HK" => [rosa.id], "Rosa-SM" => [rosa.id]})
    assert {Avatars.hash_of(rosa.id), Avatars.image("aa11")} == {nil, nil}
    assert Avatars.put(rosa.id, "aa11", "one")
    assert Avatars.put(rosa.id, "bb22", "two")
    assert Avatars.image("aa11") == nil
    assert Avatars.image("bb22") == %{bytes: "two", type: "image/webp", hash: "bb22"}
    assert Avatars.hashes()[rosa.id] == "bb22"
    assert SessionSetup.of("seed-rosa").avatars == %{rosa.id => "bb22"}

    assert Avatars.block(rosa.id, "Ada")
    refute Avatars.block(rosa.id, "Mara")
    assert %{by: "Ada"} = Avatars.block_of(rosa.id)
    assert %{by: "Ada"} = Avatars.blocks()[rosa.id]
    assert Avatars.hash_of(rosa.id) == nil
    refute Avatars.put(rosa.id, "cc33", "three")
    assert Avatars.unblock(rosa.id)
    refute Avatars.unblock(rosa.id)
    assert Avatars.put(rosa.id, "cc33", "three")

    :ok = Users.delete(rosa.id)
    assert row?(owner, rosa.id)
    assert {Avatars.hash_of(rosa.id), Avatars.block_of(rosa.id)} == {nil, nil}
    refute Avatars.put(rosa.id, "dd44", "four")
    refute Avatars.remove(rosa.id)
    assert SessionSetup.of("seed-rosa").avatars == %{}
  end

  test "the deletion goes by the last finished session, and waits while one runs", %{owner: owner} do
    ivy = Users.create("Ivy", "hash")
    :ok = Users.set_auto_delete(ivy.id, "3m")
    never = Users.create("Jo", "hash")
    ids = Enum.map(Users.activity(), & &1.user.id)
    assert ivy.id in ids and never.id not in ids
    assert Users.activity_of(ivy.id).last_session_end == nil

    add_session(owner, "ivy-one", "seed-ivy", %{"Ivy-HK" => [ivy.id, never.id]})
    assert Users.activity_of(ivy.id).playing
    ended = millis(now())
    finish(owner, "seed-ivy", ended)
    activity = Users.activity_of(ivy.id)
    assert activity.playing == false
    assert millis(activity.last_session_end) == ended

    :ok = Users.mark_warned(ivy.id, ended)
    assert millis(Users.activity_of(ivy.id).warned_at) == ended
    # A new period takes the warning back
    :ok = Users.set_auto_delete(ivy.id, "1y")
    assert Users.activity_of(ivy.id).warned_at == nil
  end

  test "two-factor login counts once confirmed, each step and recovery code once" do
    kai = Users.create("Kai", "hash")
    :ok = TwoFactor.set_up(kai.id, "sealed-secret")
    assert Users.find_active(kai.id).two_factor == false
    assert TwoFactor.of(kai.id).enabled_at == nil

    :ok = TwoFactor.enable(kai.id, ["h1", "h2", "h2"])
    assert Users.find_active(kai.id).two_factor == true
    assert TwoFactor.codes_left(kai.id) == 2
    # A step works once, an older one never again
    assert TwoFactor.use_step(kai.id, 100)
    assert TwoFactor.use_step(kai.id, 100) == false
    assert TwoFactor.use_step(kai.id, 99) == false
    assert TwoFactor.use_step(kai.id, 101)
    assert TwoFactor.use_code(kai.id, "h1")
    assert TwoFactor.use_code(kai.id, "h1") == false
    assert TwoFactor.use_code(kai.id, "nope") == false
    assert TwoFactor.codes_left(kai.id) == 1

    :ok = TwoFactor.replace_codes(kai.id, ["h3"])
    assert TwoFactor.use_code(kai.id, "h2") == false
    :ok = TwoFactor.disable(kai.id)
    assert TwoFactor.of(kai.id) == nil
    assert TwoFactor.codes_left(kai.id) == 0
    assert Users.find_active(kai.id).two_factor == false

    # Deleting the account takes it along
    :ok = TwoFactor.set_up(kai.id, "sealed")
    :ok = TwoFactor.enable(kai.id, ["h4"])
    :ok = Users.delete(kai.id)
    assert TwoFactor.of(kai.id) == nil
    assert TwoFactor.codes_left(kai.id) == 0
  end

  test "an account kept out loses its logins and is let in again" do
    nora = Users.create("Nora", "hash", now(), "nora@example.org")
    :ok = LoginSessions.create("nora-login", nora.id, later(3600))
    :ok = LoginSessions.create("nora-bridge", nora.id, later(3600), method: "bridge")

    # A time-out: the logins are gone (the bridge's too), the account says until when, why and by whom
    until = later(86_400)
    :ok = Users.block(nora.id, until, "Spam", "Admin")
    assert LoginSessions.login_of("nora-login") == nil
    assert LoginSessions.login_of("nora-bridge") == nil
    timed_out = Users.find_active(nora.id)
    assert User.kept_out?(timed_out, now())
    assert {timed_out.block.reason, timed_out.block.by} == {"Spam", "Admin"}
    refute User.kept_out?(timed_out, DateTime.add(until, 1, :second))
    assert Block.holds?(Users.account(nora.id).block, now())
    # They are still found for a login (to be told why)
    assert Users.find_login("nora@example.org").id == nora.id

    # A suspension has no end; taking it back clears everything
    :ok = Users.block(nora.id, nil, nil, "Admin")
    assert User.kept_out?(Users.find_active(nora.id), DateTime.add(now(), 10 * 365 * 86_400, :second))
    :ok = Users.unblock(nora.id)
    assert Users.find_active(nora.id).block == nil

    # A deleted account is no longer found
    :ok = Users.block(nora.id, nil, "x", "Admin")
    :ok = Users.delete(nora.id)
    assert Users.account(nora.id) == nil
  end

  test "an account is linked to one provider's user, logins keep their method, a login link works once" do
    lea = Users.create("Lea", "hash", now(), "lea@example.org")
    max = Users.create("Max", "hash")
    assert Users.find_by_subject("sub-1") == nil
    assert Users.link_subject(lea.id, "sub-1")
    assert Users.find_by_subject("sub-1").id == lea.id
    # Another account can't take it, and Lea keeps hers
    assert Users.link_subject(max.id, "sub-1") == false
    assert Users.link_subject(lea.id, "sub-2") == false
    assert Users.link_subject(lea.id, "sub-1")

    expires = later(86_400)
    :ok = LoginSessions.create(String.duplicate("a", 64), lea.id, expires, method: "oidc")
    :ok = LoginSessions.create(String.duplicate("b", 64), max.id, expires)
    assert LoginSessions.login_of(String.duplicate("a", 64)) == {lea.id, "oidc"}
    assert LoginSessions.login_of(String.duplicate("b", 64)) == {max.id, "password"}

    :ok = LoginLinks.create(String.duplicate("c", 64), lea.id, expires)
    :ok = LoginLinks.create(String.duplicate("d", 64), lea.id, later(-1))
    assert LoginLinks.use_link(String.duplicate("c", 64)) == lea.id
    assert LoginLinks.use_link(String.duplicate("c", 64)) == nil
    # Expired, or none
    assert LoginLinks.use_link(String.duplicate("d", 64)) == nil
    assert LoginLinks.use_link(String.duplicate("e", 64)) == nil
  end

  test "a new address waits for its link, which works once and not after it ran out" do
    mia = Users.create("Mia", "hash", now(), "mia@example.org")
    at = now()
    expires = DateTime.add(at, 2 * 86_400, :second)
    :ok = EmailChanges.create("mia-first", mia.id, "mia@example.net", expires, at)
    :ok = EmailChanges.create("mia-second", mia.id, "mia@example.com", expires, at)
    assert EmailChanges.pending(mia.id, at) == "mia@example.com"
    # The older one was replaced; the newer works once
    assert EmailChanges.take("mia-first", at) == nil
    assert EmailChanges.take("mia-second", at).email == "mia@example.com"
    assert EmailChanges.take("mia-second", at) == nil
    assert EmailChanges.pending(mia.id, at) == nil
    # One that ran out is gone too, without its change
    :ok = EmailChanges.create("mia-late", mia.id, "mia@example.de", expires, at)
    assert EmailChanges.pending(mia.id, expires) == nil
    assert EmailChanges.take("mia-late", expires) == nil
  end

  test "a bridge key's logins are counted, touched now and then, listed, and the oldest give way" do
    nils = Users.create("Nils", "hash")
    at = now()
    expires = DateTime.add(at, 86_400, :second)
    assert LoginSessions.create_within(2, "nils-k1", nils.id, expires, at, "bridge")
    assert LoginSessions.create_within(2, "nils-k2", nils.id, DateTime.add(expires, 1, :second), at, "bridge")
    assert LoginSessions.create_within(2, "nils-k3", nils.id, expires, at, "bridge") == false
    # Another kind of login doesn't count
    assert LoginSessions.create_within(2, "nils-pw", nils.id, expires, at, "password")
    assert Enum.map(LoginSessions.logins(nils.id, "bridge", at), & &1.token_hash) -- ["nils-k1", "nils-k2"] == []

    :ok = LoginSessions.touch("nils-k1", at)
    [first] = Enum.filter(LoginSessions.logins(nils.id, "bridge", at), &(&1.token_hash == "nils-k1"))
    assert millis(first.last_used_at) == millis(at)
    # Not again within the five minutes
    :ok = LoginSessions.touch("nils-k1", DateTime.add(at, 60, :second))
    [again] = Enum.filter(LoginSessions.logins(nils.id, "bridge", at), &(&1.token_hash == "nils-k1"))
    assert millis(again.last_used_at) == millis(at)

    assert LoginSessions.delete_own(nils.id, "nils-k2")
    assert LoginSessions.delete_own(nils.id, "nils-k2") == false
    assert LoginSessions.keep_newest(nils.id, "bridge", 0) == 1
    assert LoginSessions.logins(nils.id, "bridge", at) == []
    assert LoginSessions.user_of("nils-pw", at) == nils.id
  end

  test "a provider's logout ends the logins of its session, and the user's of before without one" do
    otto = Users.create("Otto", "hash")
    expires = later(86_400)
    :ok = LoginSessions.create("otto-s1", otto.id, expires, method: "oidc", provider_session: "sid-1")
    :ok = LoginSessions.create("otto-s2", otto.id, expires, method: "oidc", provider_session: "sid-2")
    :ok = LoginSessions.create("otto-old", otto.id, expires, method: "oidc")
    :ok = LoginSessions.create("otto-pw", otto.id, expires)
    assert LoginSessions.delete_of_provider_session("oidc", "sid-1", nil) == 1
    assert LoginSessions.delete_of_provider_session("oidc", "sid-2", otto.id) == 2
    assert LoginSessions.user_of("otto-pw") == otto.id
    :ok = LoginSessions.create("otto-s3", otto.id, expires, method: "oidc", provider_session: "sid-3")
    assert LoginSessions.delete_of(otto.id, "oidc") == 1
    assert LoginSessions.user_of("otto-pw") == otto.id
  end
end
