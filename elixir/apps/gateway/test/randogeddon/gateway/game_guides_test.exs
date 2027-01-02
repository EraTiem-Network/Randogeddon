defmodule Randogeddon.Gateway.GameGuidesTest do
  # The games' pages (/internal/games, /guide, /apworld) through the internal API, the library running shell scripts in
  # place of list_games.py and game_guides.py; the answers are held to contract/gateway/game_guide.json and game_index.json
  use ExUnit.Case, async: true

  import Plug.Conn
  import Plug.Test

  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Archipelago
  alias Randogeddon.Gateway.InternalApi
  alias Randogeddon.Gateway.Test.ApworldFiles

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder
  @moduletag :capture_log

  @contract Path.expand("../../../../../../contract/gateway", __DIR__)
  @meadow "Meadow%20Quest"

  setup %{tmp_dir: tmp} do
    home = Path.join(tmp, "archipelago/0.6.8")
    library = Path.join(tmp, "data/apworlds/0.6.8")
    File.mkdir_p!(home)
    File.mkdir_p!(library)
    File.write!(Path.join(home, "MultiServer.py"), "")
    bytes = ApworldFiles.zip([{"meadow/__init__.py", "x"}])
    File.write!(Path.join(library, "meadow.apworld"), bytes)

    File.write!(Path.join(home, "list_games.py"), ~S"""
    echo '{"games":[{"game":"Meadow Quest","apworld":"meadow.apworld","needsFile":"meadow.sfc"},
    {"game":"Celeste","module":"worlds.celeste"},{"game":"Secret"}]}' > "$1"
    """)

    # What the script writes: the sample before the gateway's own part, and games with less
    meadow =
      "game_guide.json"
      |> sample()
      |> Map.drop(["release", "source", "apworld", "needsFile"])
      |> Map.put("hidden", false)

    lines = [meadow, %{"game" => "Secret", "hidden" => true}, %{"game" => "Unlisted", "hidden" => false}]
    File.write!(Path.join(home, "guides.jsonl"), Enum.map_join(lines, "\n", &JSON.encode!/1) <> "\nno JSON\n")
    File.write!(Path.join(home, "game_guides.py"), ~S(echo run >> runs; cat guides.jsonl > "$1"))

    options = [ap_root: Path.dirname(home), library: Path.dirname(library), python: "sh", user: nil]
    apworlds = start_supervised!({Apworlds, [temp_parent: Path.join(tmp, "temp")] ++ options})
    :ok = Apworlds.sync_all(apworlds)

    api =
      InternalApi.init(
        token: fn -> "s3cret" end,
        version: fn -> "0.27.14" end,
        versions: fn -> Archipelago.versions(Path.dirname(home)) end,
        apworlds: apworlds
      )

    %{api: api, home: home, bytes: bytes, apworlds: apworlds}
  end

  defp sample(name), do: @contract |> Path.join(name) |> File.read!() |> JSON.decode!()

  defp get(api, path) do
    :get |> conn("/internal/games" <> path) |> put_req_header("authorization", "Bearer s3cret") |> InternalApi.call(api)
  end

  test "the games anyone plays, and all of one: read once, by everyone asking at once", s do
    asked = 1..4 |> Enum.map(fn _n -> Task.async(fn -> get(s.api, "") end) end) |> Task.await_many(30_000)
    for answer <- asked, do: assert({answer.status, JSON.decode!(answer.resp_body)} == {200, sample("game_index.json")})
    guide = get(s.api, "/guide?game=#{@meadow}")
    assert {guide.status, JSON.decode!(guide.resp_body)} == {200, sample("game_guide.json")}
    assert File.read!(Path.join(s.home, "runs")) == "run\n"
  end

  test "a hidden game, one without a guide and an unknown one have no page", s do
    for game <- ["Secret", "Celeste", "Unlisted", "Nothing", ""],
        do: assert({game, get(s.api, "/guide?game=#{game}").status} == {game, 404})

    assert get(s.api, "/guide").status == 404
  end

  test "an APWorld's file; a bundled game has none", s do
    file = get(s.api, "/apworld?game=#{@meadow}")
    assert {file.status, file.resp_body} == {200, s.bytes}
    for game <- ["Celeste", "Nothing", ""], do: assert(get(s.api, "/apworld?game=#{game}").status == 404)
  end

  test "a script that fails is said, and tried again", s do
    script = Path.join(s.home, "game_guides.py")
    works = File.read!(script)
    File.write!(script, "echo 'ImportError: no Options'; exit 1")
    failed = get(s.api, "")
    assert failed.status == 503
    assert failed.resp_body =~ "ImportError: no Options"
    File.write!(script, works)
    assert get(s.api, "").status == 200
  end
end
