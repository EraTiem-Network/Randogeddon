defmodule Randogeddon.Core.ContractTest do
  # The contract with shared's Kotlin models: each file in contract/gateway/ (at the repository's root) is a sample of
  # one model as `ApiJson` encodes it. Here each is read into its model and written back to the same JSON; shared's
  # GatewayContractTest.kt encodes its sample objects and compares them with the same files. A later step adds its
  # models' samples to both
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Models.ApiError
  alias Randogeddon.Core.Models.Versions

  @contract Path.expand("../../../../../../contract/gateway", __DIR__)

  # Each sample's file name, and how it is read into its model and written back
  @round_trips %{
    "api_error.json" => {&ApiError.from_json/1, &ApiError.to_json/1},
    "api_error_full.json" => {&ApiError.from_json/1, &ApiError.to_json/1},
    "versions.json" => {&Versions.from_json/1, &Versions.to_json/1}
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
end
