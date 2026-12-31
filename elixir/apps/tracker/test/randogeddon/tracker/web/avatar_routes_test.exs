defmodule Randogeddon.Tracker.Web.AvatarRoutesTest do
  # The avatars through the real endpoint, against a real PostgreSQL (without TEST_DATABASE_URL left out), the moderator
  # a stand-in: uploading and removing one's own, who sees it where, an Administrator's removal and block
  use ExUnit.Case, async: false

  import ExUnit.CaptureLog, only: [capture_log: 1]
  import Plug.Conn, only: [get_resp_header: 2]
  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 2, request: 3, told: 1]

  alias Randogeddon.Core.Database
  alias Randogeddon.Core.Stores.Avatars
  alias Randogeddon.Core.Stores.Users
  alias Randogeddon.Core.TestImages
  alias Randogeddon.Tracker.Test.FakeModerator
  alias Randogeddon.Tracker.Test.PlayedSession
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :capture_log

  @own "/api/account/avatar"
  @no_avatar {404, "NO_AVATAR"}

  setup_all do: SessionHarness.start_database("tracker_avatars")

  setup do
    Database.transaction(fn -> Database.rows("DELETE FROM avatars") end)
    {moderator, fake} = FakeModerator.start()
    s = SessionCast.start(%{moderator: moderator})
    :ok = PlayedSession.play(s.id)
    Map.put(s, :fake, fake)
  end

  defp upload(s, who, bytes \\ TestImages.png(128, 128)),
    do: request(:post, @own, as: Map.fetch!(s, who), json: %{"base64" => Base.encode64(bytes)})

  # What `fun` logs, from its infos on
  defp logged(fun) do
    level = Logger.level()
    on_exit(fn -> Logger.configure(level: level) end)
    Logger.configure(level: :info)
    log = capture_log(fun)
    Logger.configure(level: level)
    log
  end

  # The person named `name` of the summary at `path`
  defp person(s, path, as, who) do
    people = json(request(:get, path, as: as))["people"]
    Enum.find(people, &(&1["name"] == s.users[who].name))
  end

  defp account(s, who), do: json(request(:get, "/api/account", as: Map.fetch!(s, who)))
  defp admin_user(s, who), do: Enum.find(json(request(:get, "/api/admin/users", as: s.ada)), &(&1["id"] == id(s, who)))
  defp id(s, who), do: s.users[who].id

  test "an upload is checked, and what the moderator made of it shows everywhere its owner does", s do
    assert %{"avatarUpload" => "on"} = account = account(s, :piet)
    refute Map.has_key?(account, "avatar")
    picture = TestImages.png(128, 128)
    assert %{"avatar" => hash} = json(upload(s, :piet, picture))
    assert [{"POST", "/check", _key, ^picture}] = FakeModerator.asked(s.fake)

    assert account(s, :piet)["avatar"] == hash
    assert json(request(:get, "/api/me", as: s.piet))["avatar"] == hash
    assert person(s, "#{s.path}/state", s.mara, :piet)["avatar"] == hash
    assert person(s, "#{s.path}/people", s.mara, :piet)["avatar"] == hash
    assert admin_user(s, :piet)["avatar"] == hash
    entry = Enum.find(json(request(:get, "/api/sessions", as: s.wim)), &(&1["id"] == s.id))
    assert entry["avatars"] == %{s.users.piet.name => hash}

    served = request(:get, "/api/avatars/#{hash}", as: s.olga)
    assert {served.status, served.resp_body} == {200, TestImages.webp(256, 256)}
    assert get_resp_header(served, "content-type") == ["image/webp"]
    assert get_resp_header(served, "cache-control") == ["private, no-cache"]
    again = request(:get, "/api/avatars/#{hash}", as: s.olga, headers: [{"if-none-match", ~s("#{hash}")}])
    assert {again.status, again.resp_body} == {304, ""}
    assert told(request(:get, "/api/avatars/#{hash}")) == {401, "NOT_LOGGED_IN"}

    # Replaced and removed: the one before is gone everywhere
    :ok = FakeModerator.answers(s.fake, FakeModerator.taken(other()))
    assert %{"avatar" => next} = json(upload(s, :piet))
    assert told(request(:get, "/api/avatars/#{hash}", as: s.olga)) == @no_avatar
    assert request(:get, "/api/avatars/#{next}", as: s.olga).status == 200
    assert request(:delete, @own, as: s.piet).status == 204
    assert told(request(:get, "/api/avatars/#{next}", as: s.olga)) == @no_avatar
    refute Map.has_key?(person(s, "#{s.path}/state", s.mara, :piet), "avatar")
  end

  # Another clean picture
  defp other do
    clean = TestImages.webp(256, 256)
    binary_part(clean, 0, byte_size(clean) - 1) <> <<1>>
  end

  test "a share link's visitor gets its session's players' avatars alone, and no account", s do
    link = SessionCast.share(s)
    %{"avatar" => theirs} = json(upload(s, :piet))
    :ok = FakeModerator.answers(s.fake, FakeModerator.taken(other()))
    %{"avatar" => watchers} = json(upload(s, :wim))
    shown = person(s, "#{link}/state", nil, :piet)
    assert shown["avatar"] == theirs
    refute Map.has_key?(shown, "userId")
    assert request(:get, "#{link}/avatars/#{theirs}").status == 200
    assert told(request(:get, "#{link}/avatars/#{watchers}")) == @no_avatar
    assert told(request(:get, "/api/watch/no-such-link/avatars/#{theirs}")) == @no_avatar
    assert told(request(:get, "#{link}/avatars/..%2F..")) == @no_avatar
  end

  test "a finished session shows the avatars as they are now, and keeps none in its archive", s do
    :ok = SessionCast.finish(s)
    %{"avatar" => hash} = json(upload(s, :piet))
    assert person(s, "#{s.path}/state", s.mara, :piet)["avatar"] == hash
    assert request(:delete, @own, as: s.piet).status == 204
    refute Map.has_key?(person(s, "#{s.path}/state", s.mara, :piet), "avatar")
    refute request(:get, "#{s.path}/archive", as: s.mara).resp_body =~ hash
  end

  test "a refused picture isn't kept: its owner is told a reason, the log says it too", s do
    :ok = FakeModerator.answers(s.fake, FakeModerator.refused(["hate"]))
    log = logged(fn -> send(self(), {:answer, upload(s, :piet)}) end)
    assert_received {:answer, refused}
    assert told(refused) == {422, "AVATAR_REFUSED"}
    assert %{"args" => %{"reasons" => "hate"}, "message" => message} = json(refused)
    assert message == "This picture can't be your avatar (it may show hate symbols). Please choose another one"
    refute refused.resp_body =~ "0.98"
    assert log =~ "#{s.users.piet.name}'s avatar was refused: hate"
    refute Map.has_key?(account(s, :piet), "avatar")
  end

  test "without an answer from the moderator nothing is taken", s do
    for answer <- [:closed, {500, "broken"}, {200, "?"}, FakeModerator.taken("no picture")] do
      :ok = FakeModerator.answers(s.fake, answer)
      assert told(upload(s, :piet)) == {503, "AVATAR_CHECK_FAILED"}
    end

    :ok = FakeModerator.answers(s.fake, {400, ""})
    assert told(upload(s, :piet)) == {400, "AVATAR_UNREADABLE"}
    assert Avatars.hashes() == %{}
  end

  test "only a whole square PNG, JPEG or WebP is even sent to it", s do
    png = TestImages.png(128, 128)

    for bytes <- ["<svg xmlns='http://www.w3.org/2000/svg'/>", TestImages.gif(128, 128), png <> "<script>", "", "x"],
        do: assert(told(upload(s, :paul, bytes)) == {400, "AVATAR_UNREADABLE"})

    for {width, height} <- [{128, 127}, {63, 63}, {1025, 1025}],
        do: assert(told(upload(s, :paul, TestImages.jpeg(width, height))) == {400, "AVATAR_SIZE"})

    assert told(upload(s, :paul, :binary.copy(<<0>>, 2 * 1024 * 1024 + 3))) == {413, "AVATAR_TOO_LARGE"}
    assert told(request(:post, @own, as: s.paul, json: %{"base64" => "?"})) == {400, "AVATAR_UNREADABLE"}
    assert request(:post, @own, as: s.paul, json: %{}).status == 400
    assert told(request(:post, @own, json: %{"base64" => ""})) == {401, "NOT_LOGGED_IN"}
    assert FakeModerator.asked(s.fake) == []
  end

  test "ten uploads an hour, each account on its own", s do
    for _ <- 1..10, do: assert(upload(s, :paul).status == 200)
    assert told(upload(s, :paul)) == {429, "TOO_MANY_AVATARS"}
    assert upload(s, :piet).status == 200
  end

  test "an Administrator removes an avatar and keeps an account from uploading, noted with who did it", s do
    path = "/api/admin/users/#{id(s, :piet)}"
    assert upload(s, :piet).status == 200
    log = logged(fn -> assert request(:delete, "#{path}/avatar", as: s.ada).status == 204 end)
    assert log =~ "#{s.users.ada.name} removed the avatar of #{s.users.piet.name}"
    assert told(request(:delete, "#{path}/avatar", as: s.ada)) == @no_avatar

    assert upload(s, :piet).status == 200
    assert request(:post, "#{path}/avatar-block", as: s.ada).status == 204
    refute Map.has_key?(account(s, :piet), "avatar")
    assert account(s, :piet)["avatarUpload"] == "blocked"
    assert admin_user(s, :piet)["avatarBlock"]["by"] == s.users.ada.name
    assert told(upload(s, :piet)) == {403, "AVATARS_BLOCKED"}

    assert request(:delete, "#{path}/avatar-block", as: s.ada).status == 204
    refute Map.has_key?(admin_user(s, :piet), "avatarBlock")
    assert upload(s, :piet).status == 200

    # Nobody else, and not to themselves
    for who <- [:mara, :stu, :piet], do: assert(request(:delete, "#{path}/avatar", as: s[who]).status == 403)
    assert told(request(:post, "/api/admin/users/#{id(s, :ada)}/avatar-block", as: s.ada)) == {409, "NOT_YOUR_OWN"}
  end

  test "it goes with its account", s do
    assert %{"avatar" => hash} = json(upload(s, :piet))
    :ok = Users.delete(id(s, :piet))
    assert told(request(:get, "/api/avatars/#{hash}", as: s.olga)) == @no_avatar
  end
end

defmodule Randogeddon.Tracker.Web.AvatarRoutesOffTest do
  # Without a moderator: uploading isn't offered
  use ExUnit.Case, async: false

  import Randogeddon.Tracker.Test.EndpointHarness, only: [json: 1, request: 3, told: 1]

  alias Randogeddon.Core.TestImages
  alias Randogeddon.Tracker.Test.SessionCast
  alias Randogeddon.Tracker.Test.SessionHarness

  @moduletag :database
  @moduletag :capture_log

  setup_all do: SessionHarness.start_database("tracker_no_avatars")
  setup do: SessionCast.start()

  test "no upload without a moderator, and the account says so", s do
    assert json(request(:get, "/api/account", as: s.piet))["avatarUpload"] == "off"
    upload = %{"base64" => Base.encode64(TestImages.png(128, 128))}
    assert told(request(:post, "/api/account/avatar", as: s.piet, json: upload)) == {409, "AVATARS_OFF"}
    assert request(:delete, "/api/account/avatar", as: s.piet).status == 204
  end
end
