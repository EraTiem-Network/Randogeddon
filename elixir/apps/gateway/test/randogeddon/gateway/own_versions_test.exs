defmodule Randogeddon.Gateway.OwnVersionsTest do
  # A session on an older APWorld, end to end with shell scripts as Archipelago's: chosen for its generation, then its
  # spoiler log's later levels and its logic with the same one. The scripts print the worlds folder they were given
  use ExUnit.Case, async: false

  alias Randogeddon.Core.Models.ApworldUpload
  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Gateway.Apworlds
  alias Randogeddon.Gateway.Apworlds.Versions
  alias Randogeddon.Gateway.Generator
  alias Randogeddon.Gateway.Logic
  alias Randogeddon.Gateway.SessionDirs
  alias Randogeddon.Gateway.SpoilerStages
  alias Randogeddon.Gateway.Test.ApworldFiles

  @moduletag :tmp_dir
  @moduletag :linux
  @moduletag :shared_folder

  @list_games ~S"""
  echo '{"games":[{"game":"Celeste","apworld":"celeste.apworld"}]}' > "$1"
  """
  @worlds ~S"""
  echo "worlds: $(grep -a -o 'text [a-z]*' "${RANDOGEDDON_WORLDS:-custom_worlds}/celeste.apworld")"
  """
  @generate @worlds <>
              ~S"""
              echo placed > "$4/AP_1_Spoiler.txt"; touch "$4/AP_1.zip"
              """
  @logic @worlds <>
           ~S"""
           echo '[randogeddon-logic] {"ready": true}'; while read -r q; do :; done
           """

  setup %{tmp_dir: tmp} do
    home = Path.join(tmp, "archipelago/0.6.8")
    data = Path.join(tmp, "data")
    File.mkdir_p!(home)

    scripts = [
      {"MultiServer.py", ""},
      {"list_games.py", @list_games},
      {"Generate.py", @generate},
      {"logic_run.py", @logic}
    ]

    for {name, text} <- scripts, do: File.write!(Path.join(home, name), text)
    dirs = SessionDirs.new(data)
    common = [ap_root: Path.dirname(home), python: "sh", user: nil, temp_parent: Path.join(tmp, "temp")]
    start_supervised!({Apworlds, common ++ [library: Path.join(data, "apworlds"), name: Apworlds]})
    seam = common ++ [data_dir: data, apworlds: Apworlds]
    generator = start_supervised!({Generator, seam ++ [at_once: 1, look_every: 60_000]})
    # As the zygote has the newest worlds imported, a run with others must not come from it
    logic = start_supervised!({Logic, seam ++ [spawner: {:zygote, fn _release -> nil end}, socket_parent: tmp]})
    [old, new] = for text <- ["old", "newest"], do: ApworldFiles.zip([{"celeste/__init__.py", "text #{text}"}])
    Enum.each([old, new], &upload/1)
    %{home: home, generator: generator, logic: logic, dirs: dirs, old: Versions.hash(old), new: Versions.hash(new)}
  end

  defp upload(bytes) do
    files = [%{file_name: "celeste.apworld", base64: Base.encode64(bytes)}]

    {:ok, %{results: [%{error: nil}]}} =
      Apworlds.upload(Apworlds, %ApworldUpload{release: "0.6.8", files: files, replace: true})
  end

  defp generate(ctx, id, versions) do
    yamls = [%{file_name: "a.yaml", content: "game: Celeste"}]
    request = %GenerateRequest{yamls: yamls, ap_version: "0.6.8", games: ["Celeste"], versions: versions}
    {:ok, result} = Generator.generate(ctx.generator, id, request)
    result
  end

  defp logged?(logic, id, text) do
    case Logic.log(logic, id, 0) do
      nil -> false
      %{lines: lines} -> Enum.any?(lines, &(&1.text =~ text))
    end
  end

  defp await(what, tries \\ 250) do
    cond do
      what.() -> :ok
      tries == 0 -> flunk("not within the time")
      true -> Process.sleep(20) && await(what, tries - 1)
    end
  end

  test "the chosen version generates, and the session stays on it", ctx do
    result = generate(ctx, "quick-fox", %{"Celeste" => ctx.old})
    assert result.seed_name == "1"
    assert "worlds: text old" in result.log
    assert SpoilerStages.read(ctx.dirs, "quick-fox").apworlds == %{"celeste.apworld" => ctx.old}

    :ok = Logic.server_running(ctx.logic, "quick-fox")
    await(fn -> logged?(ctx.logic, "quick-fox", "worlds: text old") end)
    assert logged?(ctx.logic, "quick-fox", "with an older celeste.apworld")

    send(ctx.generator, :look)
    await(fn -> inspect(Generator.spoiler_log(ctx.generator, "quick-fox", 0, 100)) =~ "worlds: text old" end)
  end

  test "a release with packages of its own runs on its own Python", ctx do
    python = Path.join(ctx.home, ".venv/bin/python")
    File.mkdir_p!(Path.dirname(python))
    File.write!(python, "#!/bin/sh\necho its own\nexec sh \"$@\"\n")
    File.chmod!(python, 0o755)
    assert "its own" in generate(ctx, "calm-heron", %{}).log
  end

  test "without a choice the newest, and a version that isn't kept says so", ctx do
    result = generate(ctx, "calm-heron", %{})
    assert "worlds: text newest" in result.log
    assert SpoilerStages.read(ctx.dirs, "calm-heron").apworlds == %{"celeste.apworld" => ctx.new}

    result = generate(ctx, "slow-owl", %{"Celeste" => String.duplicate("0", 64)})
    assert result.seed_name == nil
    assert hd(result.log) =~ "celeste.apworld isn't kept any more"
  end
end
