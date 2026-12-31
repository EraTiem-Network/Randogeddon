defmodule Randogeddon.Tracker.Accounts.ModeratorTest do
  # The moderator's client: what it asks, and that only a whole, clean answer lets a picture through
  use ExUnit.Case, async: true

  alias Randogeddon.Core.TestImages
  alias Randogeddon.Tracker.Accounts.Moderator
  alias Randogeddon.Tracker.Config
  alias Randogeddon.Tracker.Test.FakeModerator

  setup do
    {moderator, fake} = FakeModerator.start()
    %{moderator: moderator, fake: fake}
  end

  defp check(%{moderator: moderator, fake: fake}, answer) do
    :ok = FakeModerator.answers(fake, answer)
    Moderator.check(moderator, "picture")
  end

  test "set up only with an address and a key, which is in no log" do
    of = fn env -> env |> Config.from_env() |> elem(1) |> Moderator.of() end
    assert of.(%{}) == nil
    assert of.(%{"MODERATOR_KEY" => "k", "MODERATOR_URL" => ""}) == nil
    moderator = of.(%{"MODERATOR_KEY" => "s3cret-key", "MODERATOR_URL" => "http://moderator:8003/"})
    assert %Moderator{url: "http://moderator:8003", key: "s3cret-key"} = moderator
    refute inspect(moderator) =~ "s3cret-key"
  end

  test "asks with the key and the picture's bytes, takes the clean picture", s do
    clean = TestImages.webp(256, 256)
    assert check(s, FakeModerator.taken(clean)) == {:ok, clean}
    assert FakeModerator.asked(s.fake) == [{"POST", "/check", [FakeModerator.key()], "picture"}]
  end

  test "a refused picture says why", s do
    assert check(s, FakeModerator.refused(["hate", "sexual"])) == {:refused, ["sexual", "hate"]}
    # An unknown or missing reason is refused all the same
    assert check(s, FakeModerator.refused(["new"])) == {:refused, ["other"]}
    assert check(s, {200, %{"ok" => false}}) == {:refused, ["other"]}
    assert check(s, {422, %{"error" => "no picture"}}) == :unreadable
  end

  test "anything else never lets a picture through", s do
    for answer <- [
          :closed,
          {401, ""},
          {500, "broken"},
          {503, "busy"},
          {302, ""},
          {200, "not json"},
          {200, []},
          {200, %{"ok" => true}},
          {200, %{"ok" => "true", "image" => "eA=="}},
          {200, %{"ok" => true, "image" => "?"}},
          FakeModerator.taken("no picture"),
          FakeModerator.taken(TestImages.png(256, 256)),
          FakeModerator.taken(TestImages.webp(512, 512)),
          FakeModerator.taken(TestImages.webp(256, 256, 4))
        ] do
      assert {:unavailable, _why} = check(s, answer), inspect(answer)
    end
  end

  # A WebP of 256 x 256 (its extended header) with these chunks after it
  defp extended(chunks) do
    body =
      for {name, data} <- [{"VP8X", <<0::32, 255::little-24, 255::little-24>>} | chunks], into: "WEBP" do
        name <> <<byte_size(data)::little-32>> <> data <> :binary.copy(<<0>>, rem(byte_size(data), 2))
      end

    "RIFF" <> <<byte_size(body)::little-32>> <> body
  end

  test "a clean picture has neither metadata nor animation" do
    assert Moderator.clean?(extended([{"ALPH", "abc"}, {"VP8 ", "pixels"}]))
    for name <- ["EXIF", "XMP ", "ICCP", "ANIM", "ANMF", "abcd"], do: refute(Moderator.clean?(extended([{name, "x"}])))
    refute Moderator.clean?(extended([{"VP8 ", :binary.copy(<<0>>, 300 * 1024)}]))
  end
end
