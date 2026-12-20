defmodule Randogeddon.Gateway.ConnectionLimitsTest do
  # The connections not in a slot yet, counted (ConnectionLimitsTest.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Gateway.ConnectionLimits
  alias Randogeddon.Gateway.ConnectionLimits.Limits

  defp ticket(connections, address \\ "203.0.113.7") do
    assert {:ok, ticket} = ConnectionLimits.enter(connections, address)
    ticket
  end

  test "only so many wait for their Connect at once" do
    connections = start_supervised!({ConnectionLimits, limits: %Limits{waiting: 3}})
    [first | _] = Enum.map(1..3, &ticket(connections, "203.0.113.#{&1}"))
    assert ConnectionLimits.enter(connections, "198.51.100.1") == {:full, :all}
    # One gone: its place is free again, once (a second leave gives nothing back)
    :ok = ConnectionLimits.leave(connections, first)
    :ok = ConnectionLimits.leave(connections, first)
    ticket(connections, "198.51.100.1")
    assert ConnectionLimits.enter(connections, "198.51.100.2") == {:full, :all}
  end

  test "the ones in a slot aren't limited" do
    connections = start_supervised!({ConnectionLimits, limits: %Limits{waiting: 3}})

    joined =
      for _ <- 1..50 do
        ticket = ticket(connections)
        :ok = ConnectionLimits.joined(connections, ticket)
        ticket
      end

    assert Enum.all?(joined, &ConnectionLimits.joined?(connections, &1))
    next = ticket(connections)
    refute ConnectionLimits.joined?(connections, next)
    # Leaving after joining doesn't free a waiting place twice
    Enum.each(joined, &ConnectionLimits.leave(connections, &1))
    ticket(connections)
    ticket(connections)
    assert ConnectionLimits.enter(connections, "203.0.113.7") == {:full, :all}
  end

  test "one address holds at most 32 places, an IPv6 network as one" do
    connections = start_supervised!(ConnectionLimits)
    one = Enum.map(1..32, fn _ -> ticket(connections, "203.0.113.7") end)
    # The 33rd isn't let in; another address is
    assert ConnectionLimits.enter(connections, "203.0.113.7") == {:full, :address}
    ticket(connections, "203.0.113.8")
    # In a slot or gone: room for the next one from there
    :ok = ConnectionLimits.joined(connections, hd(one))
    ticket(connections, "203.0.113.7")
    assert ConnectionLimits.enter(connections, "203.0.113.7") == {:full, :address}
    :ok = ConnectionLimits.leave(connections, List.last(one))
    ticket(connections, "203.0.113.7")
    # Any address of a /64 counts for the whole network; the next /64 is another
    Enum.each(1..32, &ticket(connections, "2001:db8:1:2::#{&1}"))
    assert ConnectionLimits.enter(connections, "2001:db8:1:2:ffff::1") == {:full, :address}
    assert ConnectionLimits.waiting_from(connections, "[2001:db8:1:2::abcd]") == 32
    ticket(connections, "2001:db8:1:3::1")
  end

  test "a connection that ends gives its place back by itself" do
    connections = start_supervised!({ConnectionLimits, limits: %Limits{waiting: 1}})
    test = self()

    pid =
      spawn(fn ->
        send(test, ConnectionLimits.enter(connections, "203.0.113.7"))
        Process.sleep(:infinity)
      end)

    assert_receive {:ok, _ticket}
    assert ConnectionLimits.enter(connections, "203.0.113.8") == {:full, :all}
    Process.exit(pid, :kill)
    # Its end is seen before the next call is served once the monitor fired
    Process.sleep(50)
    ticket(connections, "203.0.113.8")
    assert ConnectionLimits.waiting_from(connections, "203.0.113.7") == 0
  end

  test "a name for the log has no control characters" do
    assert ConnectionLimits.printable("Alice\n2026 INFO fake") == "Alice?2026 INFO fake"
    assert ConnectionLimits.printable(nil) == ""
    assert String.length(ConnectionLimits.printable(String.duplicate("x", 500))) == 80
    assert ConnectionLimits.without_controls("a\nb\r\tc", " ") == "a b  c"
    assert ConnectionLimits.printable("a\u0085b\u007Fc") == "a?b?c"
  end
end
