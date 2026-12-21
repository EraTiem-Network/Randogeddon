defmodule Randogeddon.Core.AddressRangeTest do
  # Addresses and ranges as shared's Addresses.kt reads them (AddressesTest.kt's cases among them)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.AddressRange

  test "the bytes of an address literal" do
    assert AddressRange.address_bytes("203.0.113.7") == <<203, 0, 113, 7>>
    # Leading zeros are the number (not octal), at most three digits
    assert AddressRange.address_bytes("010.0.0.1") == <<10, 0, 0, 1>>
    assert AddressRange.address_bytes("0010.0.0.1") == nil
    assert AddressRange.address_bytes("256.0.0.1") == nil
    assert AddressRange.address_bytes("1.2.3") == nil
    assert AddressRange.address_bytes("[::1]") == <<0::120, 1>>
    assert AddressRange.address_bytes("fe80::1%eth0") == <<0xFE, 0x80, 0::104, 1>>
    # An IPv4 address written as IPv6 is that IPv4 address
    assert AddressRange.address_bytes("::ffff:203.0.113.7") == <<203, 0, 113, 7>>
    assert AddressRange.address_bytes("proxy.example") == nil
    assert AddressRange.address_bytes("") == nil
  end

  test "address ranges" do
    docker = AddressRange.parse("172.16.0.0/12")
    assert AddressRange.member?(docker, "172.18.0.3")
    assert AddressRange.member?(docker, "172.31.255.255")
    refute AddressRange.member?(docker, "172.32.0.1")
    assert AddressRange.member?(docker, "::ffff:172.18.0.3")
    refute AddressRange.member?(docker, "anything")
    one = AddressRange.parse(" 203.0.113.7 ")
    assert AddressRange.member?(one, "203.0.113.7")
    refute AddressRange.member?(one, "203.0.113.8")
    six = AddressRange.parse("fd00::/8")
    assert AddressRange.member?(six, "fd12:3456::1")
    assert AddressRange.member?(six, "[fd12:3456::1]")
    refute AddressRange.member?(six, "fe80::1")
    refute AddressRange.member?(six, "172.18.0.3")
    assert AddressRange.member?(AddressRange.parse("0.0.0.0/0"), "198.51.100.1")

    # Names are never looked up, and nothing else is a range
    wrong = ["traefik", "localhost", "300.1.2.3", "1.2.3", "172.16.0.0/33", "fd00::/129", "10.0.0.0/x", "10.0.0.0/-1"]

    for text <- wrong do
      assert AddressRange.parse(text) == nil, text
    end

    assert AddressRange.parse("") == nil
  end

  test "the trusted proxies" do
    assert AddressRange.trusted_proxies("") == {:ok, []}
    assert AddressRange.trusted_proxies(" , ,") == {:ok, []}
    assert {:ok, [_, _, last]} = AddressRange.trusted_proxies("10.0.0.0/8,172.16.0.0/12 , 10.0.0.5")
    assert AddressRange.member?(last, "10.0.0.5")

    assert AddressRange.trusted_proxies("172.16.0.0/12,traefik") ==
             {:error, "TRUSTED_PROXIES: traefik is neither an address nor a CIDR range"}
  end

  test "the forwarded address is believed only from a trusted proxy" do
    {:ok, traefik} = AddressRange.trusted_proxies("172.16.0.0/12")
    # Through Traefik: the address it saw (the last; earlier ones the client wrote itself)
    assert AddressRange.client_address("172.18.0.2", ["198.51.100.1, 203.0.113.7"], traefik) == "203.0.113.7"
    assert AddressRange.client_address("172.18.0.2", ["198.51.100.1", " 203.0.113.7 "], traefik) == "203.0.113.7"
    assert AddressRange.client_address("172.18.0.2", [], traefik) == "172.18.0.2"
    # Past Traefik, straight to the port: whatever the header says, the peer counts
    assert AddressRange.client_address("192.0.2.50", ["203.0.113.99"], traefik) == "192.0.2.50"
    # Nothing set: every peer is believed, as before the setting
    assert AddressRange.client_address("192.0.2.50", ["203.0.113.99"], []) == "203.0.113.99"
    assert AddressRange.client_address("192.0.2.50", [" , "], []) == "192.0.2.50"
  end

  test "an IPv6 network counts as one address" do
    assert AddressRange.address_key("2001:db8:1:2::1") == AddressRange.address_key("2001:db8:1:2:ffff:ffff:ffff:ffff")
    assert AddressRange.address_key("2001:db8:1:2::1") == AddressRange.address_key("[2001:DB8:1:2:0:0:0:9]")
    assert AddressRange.address_key("2001:db8:1:2::1") == "20010db800010002::/64"
    refute AddressRange.address_key("2001:db8:1:2::1") == AddressRange.address_key("2001:db8:1:3::1")
    assert AddressRange.address_key("203.0.113.7") == "203.0.113.7"
    # An IPv4 address written as IPv6 is that address
    assert AddressRange.address_key("::ffff:203.0.113.7") == "203.0.113.7"
    # Not a literal: as it is, never looked up
    assert AddressRange.address_key("some-proxy") == "some-proxy"
  end
end
