defmodule Randogeddon.Core.ContractTest do
  # The contract with shared's Kotlin models: each file in contract/gateway/ (at the repository's root) is a sample of
  # one model as `ApiJson` encodes it. Here each is read into its model and written back to the same JSON; shared's
  # GatewayContractTest.kt encodes its sample objects and compares them with the same files. A later step adds its
  # models' samples to both
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.GenerateRequest
  alias Randogeddon.Core.Models.GenerateResult
  alias Randogeddon.Core.Models.GenerationProgress
  alias Randogeddon.Core.Models.LogLines
  alias Randogeddon.Core.Models.SeedInfo
  alias Randogeddon.Core.Models.SeedInstall
  alias Randogeddon.Core.Models.SeedUpload
  alias Randogeddon.Core.Models.SpoilerProgress
  alias Randogeddon.Core.Models.Versions

  @contract Path.expand("../../../../../../contract/gateway", __DIR__)

  # Each sample's file name, and how it is read into its model and written back
  @round_trips %{
    "api_error.json" => {&ApiError.from_json/1, &ApiError.to_json/1},
    "api_error_full.json" => {&ApiError.from_json/1, &ApiError.to_json/1},
    "versions.json" => {&Versions.from_json/1, &Versions.to_json/1},
    "generate_request.json" => {&GenerateRequest.from_json/1, &GenerateRequest.to_json/1},
    "generate_result.json" => {&GenerateResult.from_json/1, &GenerateResult.to_json/1},
    "generate_result_seed.json" => {&GenerateResult.from_json/1, &GenerateResult.to_json/1},
    "generation_progress.json" => {&GenerationProgress.from_json/1, &GenerationProgress.to_json/1},
    "spoiler_progress.json" => {&SpoilerProgress.from_json/1, &SpoilerProgress.to_json/1},
    "log_lines.json" => {&LogLines.from_json/1, &LogLines.to_json/1},
    "seed_upload.json" => {&SeedUpload.from_json/1, &SeedUpload.to_json/1},
    "seed_install.json" => {&SeedInstall.from_json/1, &SeedInstall.to_json/1},
    "seed_info.json" => {&SeedInfo.from_json/1, &SeedInfo.to_json/1}
  }

  test "every sample has its model and every model its sample" do
    files = @contract |> Path.join("*.json") |> Path.wildcard() |> Enum.map(&Path.basename/1) |> MapSet.new()
    assert files == @round_trips |> Map.keys() |> MapSet.new()
  end

  test "a sample reads into its model and writes back the same" do
    for {name, {read, write}} <- @round_trips do
      text = File.read!(Path.join(@contract, name))
      assert {:ok, value} = read.(text), name
      written = write.(value)
      assert JSON.decode!(written) == JSON.decode!(text), name
      # Compact, as kotlinx.serialization writes it
      assert written == JSON.encode!(JSON.decode!(written)), name
    end
  end

  test "the full sample's fields" do
    {:ok, error} = @contract |> Path.join("api_error_full.json") |> File.read!() |> ApiError.from_json()

    assert error == %ApiError{
             message: "No session brave-otter",
             code: "NO_SESSION",
             args: %{"id" => "brave-otter"},
             detail: "MultiServer said: gone"
           }
  end

  test "unknown keys are ignored, a default is written, nil is left out" do
    assert {:ok, error} = ApiError.from_json(~s({"message":"x","later":{"a":1},"code":null}))
    assert error == %ApiError{message: "x"}
    assert JSON.decode!(ApiError.to_json(error)) == %{"message" => "x", "args" => %{}}
  end

  test "types are taken strictly, as Kotlin takes them" do
    assert {:error, "message: not a string"} = ApiError.from_json(~s({"message":1}))
    assert {:error, "message: missing"} = ApiError.from_json("{}")
    assert {:error, "message: missing"} = ApiError.from_json(~s({"message":null}))
    assert {:error, "args: not an object"} = ApiError.from_json(~s({"message":"x","args":null}))
    assert {:error, "args: not an object of strings"} = ApiError.from_json(~s({"message":"x","args":{"a":1}}))
    assert {:error, "Not a JSON object"} = ApiError.from_json("[]")
    assert {:error, "Not JSON"} = ApiError.from_json("{")
    assert {:error, "versions: not a list of strings"} = Versions.from_json(~s("0.6.8"))
    assert {:error, "versions: not a list of strings"} = Versions.from_json(~s(["0.6.8", 1]))
  end

  test "a generation's request: its defaults as shared's, the plando modules there are, each once" do
    assert {:ok, request} = GenerateRequest.from_json(~s({"yamls":[],"apVersion":"0.6.8"}))

    assert request == %GenerateRequest{
             yamls: [],
             ap_version: "0.6.8",
             keys: %{min: 1, max: 1},
             plando: ["bosses", "connections", "texts"]
           }

    assert {:ok, %{keys: %{min: 2, max: 2}, plando: ["items", "bosses"]}} =
             GenerateRequest.from_json(
               ~s({"yamls":[],"apVersion":"0.6.8","keys":{"min":2},"plando":["items","bosses","items"]})
             )

    assert {:error, "plando: not a plando module"} =
             GenerateRequest.from_json(~s({"yamls":[],"apVersion":"0.6.8","plando":["everything"]}))

    assert {:error, "apVersion: missing"} = GenerateRequest.from_json(~s({"yamls":[]}))
    assert {:error, "yamls: missing"} = GenerateRequest.from_json(~s({"apVersion":"0.6.8"}))

    assert {:error, "progressionBalancing: not a number"} =
             GenerateRequest.from_json(~s({"yamls":[],"apVersion":"0.6.8","progressionBalancing":1.0}))
  end

  test "numbers beyond an Int or a Long are refused" do
    assert {:error, "percent: not a number"} = GenerationProgress.from_json(~s({"stage":"DONE","percent":2147483648}))
    assert {:ok, _} = GenerationProgress.from_json(~s({"stage":"DONE","percent":2147483647}))
    assert {:error, "stage: not a stage"} = GenerationProgress.from_json(~s({"stage":"done","percent":1}))
    assert {:ok, %{last: 9_223_372_036_854_775_807}} = LogLines.from_json(~s({"lines":[],"last":9223372036854775807}))
    assert {:error, "last: not a number"} = LogLines.from_json(~s({"lines":[],"last":9223372036854775808}))
  end
end
