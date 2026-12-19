defmodule Randogeddon.Gateway.LogsTest do
  # A log line as logback.xml writes the Kotlin gateway's: time, level (Logback's names, 5 wide), module, message
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.Logs

  @at {{2026, 12, 19}, {10, 0, 0, 123}}

  defp line(level, metadata), do: level |> Logs.format("Started", @at, metadata) |> IO.chardata_to_string()

  test "a line" do
    assert line(:info, module: Randogeddon.Gateway.Starter) ==
             "2026-12-19 10:00:00.123 INFO  Randogeddon.Gateway.Starter - Started\n"

    assert line(:warning, module: Randogeddon.Gateway.Starter) =~ " WARN  Randogeddon.Gateway.Starter - "
    assert line(:error, []) =~ " ERROR - - "
    assert line(:debug, mfa: {:ranch, :start, 1}) =~ " DEBUG :ranch - "
    assert line(:critical, []) =~ " ERROR "
  end

  test "the version is RANDOGEDDON_VERSION's, else elixir/VERSION as it is written (a fourth part too)" do
    written = "../../../../../VERSION" |> Path.expand(__DIR__) |> File.read!() |> String.trim()

    if System.get_env("RANDOGEDDON_VERSION", "") == "" do
      assert Randogeddon.Gateway.version() == written
    end

    assert Randogeddon.Gateway.version() =~ ~r/\A\d+\.\d+\.\d+/
  end

  test "Mix's version is VERSION in SemVer: a fourth part as build metadata" do
    assert {:ok, _version} = :gateway |> Application.spec(:vsn) |> to_string() |> Version.parse()
  end
end
