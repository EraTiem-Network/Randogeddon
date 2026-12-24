defmodule Randogeddon.Tracker.Web.PaceTest do
  # So many calls at once, then one every so often, each key on its own (util/Pace.kt).

  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Web.Pace

  test "a burst passes, then only one a spacing, each key on its own" do
    pace = start_supervised!({Pace, name: __MODULE__, burst: 3, spacing_ms: 1000})
    now = 1_000_000
    assert for(_call <- 1..4, do: Pace.take(pace, "ann", now)) == [true, true, true, false]
    # Someone else's calls don't count
    assert Pace.take(pace, "ben", now)
    refute Pace.take(pace, "ann", now + 900)
    assert Pace.take(pace, "ann", now + 1000)
    refute Pace.take(pace, "ann", now + 1000)
    # After a while the whole burst again, not more
    later = now + 60_000
    assert for(_call <- 1..4, do: Pace.take(pace, "ann", later)) == [true, true, true, false]
  end
end
