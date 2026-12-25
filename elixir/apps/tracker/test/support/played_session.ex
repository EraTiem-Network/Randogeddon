defmodule Randogeddon.Tracker.Test.PlayedSession do
  @moduledoc """
  A session of `Randogeddon.Tracker.Test.SessionHarness` as its tracker knows it once it is connected (`play/1`), and
  its spoiler log (`log/0`), for the tests of the spoiler log and the cheats: Piet-HK (slot 1, Hollow Knight) has
  checked Crossroads, Lake and Chest are left; Couch (2, Celeste) has all of its locations left, one with a quote and
  a backslash in its name (`hostile/0`); Locks (3) is the World Locks slot, whose key to Couch lies in Piet-HK's
  Chest.
  """

  alias Randogeddon.Core.Models.AvailableAnswer
  alias Randogeddon.Core.Stores.CheatLog
  alias Randogeddon.Core.Stores.CheatLog.CheatEntry
  alias Randogeddon.Tracker.Live.Trackers
  alias Randogeddon.Tracker.Live.TrackerService
  alias Randogeddon.Tracker.State.Logic
  alias Randogeddon.Tracker.State.SessionState
  alias Randogeddon.Tracker.State.Views.FeedEvent
  alias Randogeddon.Tracker.StateFixtures

  @hostile ~S(The "End"\ )

  @hallownest %{"Crossroads" => 10, "Lake" => 11, "Chest" => 12}

  @slots %{
    "1" => %{"name" => "Piet-HK", "game" => "Hollow Knight", "type" => 1},
    "2" => %{"name" => "Couch", "game" => "Celeste", "type" => 1},
    "3" => %{"name" => "Locks", "game" => "World Locks", "type" => 1}
  }

  @doc "The name of the location of Couch's that would end its word in the console: a quote, a backslash and a space."
  @spec hostile() :: String.t()
  def hostile, do: @hostile

  @doc "Session `id`'s tracker knows its slots, their locations and items, and its lock."
  @spec play(String.t()) :: :ok
  def play(id), do: change(id, &played/1)

  defp played(s) do
    s
    |> SessionState.on_connected(1, connected(1, [10], [11, 12]))
    |> SessionState.on_connected(2, connected(2, [], [20, 21, 22]))
    |> SessionState.on_connected(3, connected(3, [], []))
    |> SessionState.on_data_package(packet(%{"data" => %{"games" => games()}}))
    |> SessionState.on_set_reply("_read_slot_data_3", packet(%{"locks" => %{"World Key 1" => "Couch"}}))
  end

  # As the tracker decodes a packet
  defp packet(value), do: value |> JSON.encode!() |> StateFixtures.json()

  defp connected(slot, checked, missing) do
    packet(%{
      "cmd" => "Connected",
      "team" => 0,
      "slot" => slot,
      "players" => [],
      "slot_info" => @slots,
      "checked_locations" => checked,
      "missing_locations" => missing
    })
  end

  defp games do
    %{
      "Hollow Knight" => game(%{"Geo" => 100, "Mantis Claw" => 101}, @hallownest),
      "Celeste" => game(%{"Strawberry" => 200}, %{"Summit" => 20, "Town" => 21, @hostile => 22}),
      "World Locks" => game(%{"World Key 1" => 7_400_000}, %{})
    }
  end

  defp game(items, locations), do: %{"item_name_to_id" => items, "location_name_to_id" => locations}

  @doc "What the session's tracker says of its state."
  @spec state(String.t(), (SessionState.t() -> result)) :: result when result: term()
  def state(id, fun), do: id |> tracker() |> TrackerService.read(fun)

  @doc "Session `id`'s state changed by `fun`."
  @spec change(String.t(), (SessionState.t() -> SessionState.t())) :: :ok
  def change(id, fun), do: id |> tracker() |> TrackerService.update(fun)

  @doc """
  Both logics count Piet-HK's available checks: the session's reaches Lake and Chest, the pack's (its count) Lake
  alone; whoever may chooses between them.
  """
  @spec counted_twice(String.t()) :: :ok
  def counted_twice(id) do
    answer = %AvailableAnswer{available: %{1 => 2}, locations: %{1 => [11, 12]}}
    judged = {:live, %{judged: ["Lake", "Chest"], reachable: ["Lake"]}}

    change(id, fn s ->
      asked = Enum.filter(Logic.logic_slots(s), &(&1.slot == 1))
      s |> Logic.on_available(asked, answer) |> Logic.on_pack_count(1, judged)
    end)
  end

  defp tracker(id) do
    case Trackers.whereis(id) do
      nil -> raise "no tracker for #{id}"
      pid -> pid
    end
  end

  @doc "The cheats' lines in the session's live feed, oldest first."
  @spec feed(String.t()) :: [FeedEvent.t()]
  def feed(id), do: state(id, fn s -> s |> SessionState.events() |> Enum.filter(&(&1.type == :cheat)) end)

  @doc "The cheats logged for the session, the newest first."
  @spec logged(String.t()) :: [CheatEntry.t()]
  def logged(id), do: CheatLog.of("seed-#{id}")

  @doc "Its spoiler log, with its playthrough and its paths."
  @spec log() :: String.t()
  def log do
    Enum.join(
      [
        "Archipelago Version 0.6.8  -  Seed: 1234",
        "",
        "Filling Algorithm:               balanced",
        "Players:                         3",
        "",
        "Player 1: Piet-HK",
        "Game:                            Hollow Knight",
        "Death Link:                      No",
        "",
        "Player 2: Couch",
        "Game:                            Celeste",
        "",
        "Player 3: Locks",
        "Game:                            World Locks",
        "",
        "Locations:",
        "",
        "Crossroads (Piet-HK): Mantis Claw (Piet-HK)",
        "Lake (Piet-HK): Strawberry (Couch)",
        "Chest (Piet-HK): World Key 1 (Locks)",
        "Summit (Couch): Mantis Claw (Piet-HK)",
        "Town (Couch): Geo (Piet-HK)",
        "#{@hostile} (Couch): Strawberry (Couch)",
        "",
        "Playthrough:",
        "",
        "0: {",
        "  Geo (Piet-HK)",
        "}",
        "1: {",
        "  Crossroads (Piet-HK): Mantis Claw (Piet-HK)",
        "  Chest (Piet-HK): World Key 1 (Locks)",
        "}",
        "2: {",
        "  Summit (Couch): Mantis Claw (Piet-HK)",
        "}",
        "",
        "Paths:",
        "",
        "Summit (Couch)",
        "        Menu -> Prologue",
        "   =>   Summit Area",
        ""
      ],
      "\n"
    )
  end
end
