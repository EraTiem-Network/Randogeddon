defmodule Randogeddon.Tracker.Sessions.DashboardsTest do
  # The sessions' big parts: read where they lie (no copy into the process that asks), each owner's and session's own
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Sessions.Archives
  alias Randogeddon.Tracker.Sessions.Dashboards
  alias Randogeddon.Tracker.Sessions.LiveSession
  alias Randogeddon.Tracker.Sessions.LiveSessions

  # About 1.5 MB as terms
  defp dashboard, do: %{"summary" => %{"events" => Enum.map(1..10_000, &%{"id" => &1, "message" => [&1, &1]})}}

  # How many bytes a process of its own holds after `fun`, whose result it still has
  defp held_after(fun) do
    Task.await(
      Task.async(fn ->
        got = fun.()
        {:memory, bytes} = Process.info(self(), :memory)
        assert got != nil
        bytes
      end)
    )
  end

  test "a dashboard is its owner's and its session's, until it is forgotten" do
    assert Dashboards.get(:one, "otter") == nil
    :ok = Dashboards.put(:one, "otter", %{"a" => 1})
    :ok = Dashboards.put(:two, "otter", %{"a" => 2})
    assert {Dashboards.get(:one, "otter"), Dashboards.get(:two, "otter")} == {%{"a" => 1}, %{"a" => 2}}
    assert Dashboards.get(:one, "badger") == nil

    :ok = Dashboards.put(:one, "otter", nil)
    assert Dashboards.get(:one, "otter") == nil
    :ok = Dashboards.forget(:two, "otter")
    assert Dashboards.get(:two, "otter") == nil
  end

  test "reading one copies nothing" do
    :ok = Dashboards.put(:big, "otter", dashboard())
    assert held_after(fn -> Dashboards.get(:big, "otter") end) < 100_000
    assert held_after(fn -> LiveSessions.kept(:big, "otter") end) < 100_000
    # What an ETS table would hand out
    assert held_after(fn -> :erlang.binary_to_term(:erlang.term_to_binary(dashboard())) end) > 1_000_000
    Dashboards.forget(:big, "otter")
  end

  test "an archive is read without a copy, and gone once it is forgotten" do
    archives = :"archives_#{System.unique_integer([:positive])}"
    _pid = start_supervised!({Archives, name: archives})
    json = JSON.encode!(Map.merge(dashboard(), %{"details" => [], "packItems" => %{"1" => %{"rope" => 1}}}))
    assert Archives.remember(archives, "otter", json) == :ok
    assert Archives.ids(archives) == ["otter"]
    assert held_after(fn -> Archives.read(archives, "otter") end) < 100_000
    assert Archives.pack_items(archives, "otter") == %{"1" => %{"rope" => 1}}

    :ok = Archives.forget(archives, "otter")
    assert {Archives.read(archives, "otter"), Archives.ids(archives)} == {nil, []}
    assert Dashboards.get(archives, "otter") == nil
  end

  test "a live session itself carries no dashboard: every login's check reads all of them" do
    fields = LiveSession.__struct__() |> Map.from_struct() |> Map.keys() |> Enum.sort()
    assert fields == [:archived_people, :finish, :id, :record, :server, :setup, :time]
  end
end
