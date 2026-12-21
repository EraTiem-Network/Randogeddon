defmodule Randogeddon.Tracker.Accounts.AddressHintsTest do
  # AddressHintsTest.kt: what the first step of a forgotten password shows of an address, and how the second compares
  # the typed one
  use ExUnit.Case, async: true

  alias Randogeddon.Tracker.Accounts.PasswordResets
  alias Randogeddon.Tracker.Accounts.SecretBox

  defp box, do: SecretBox.new(:binary.list_to_bin(Enum.to_list(0..31)))

  defp made_up(input, key \\ box()) do
    mac = SecretBox.mac(key, "password reset hints", input |> String.trim() |> String.downcase())
    PasswordResets.made_up_address(mac, input)
  end

  # The shape hidden_address gives: a character, the dots, `@`, a character, the dots, the last label
  @shape ~r/\A[^@•]•••@[^@•]•••\.[^@•.]+\z/u

  test "an address shows its first characters, a fixed number of dots and its last label, in lower case" do
    assert PasswordResets.hidden_address("mia.smith@proton.me") == "m•••@p•••.me"
    assert PasswordResets.hidden_address(" Mia.Smith@Proton.ME ") == "m•••@p•••.me"
    # Not the lengths: a short one and a long one look alike
    assert PasswordResets.hidden_address("a@b.de") == "a•••@b•••.de"
    assert PasswordResets.hidden_address("alexandra.longname@mail.example.co.uk") == "a•••@m•••.uk"
    # A character outside the BMP whole
    assert PasswordResets.hidden_address("😀x@example.org") == "😀•••@e•••.org"
  end

  test "a made-up address is the same for the same input, in any case, and has a real one's shape" do
    for input <- ["Nobody", "zed", "x", "Mallory_99", "not-an-address@", "someone"] do
      address = made_up(input)
      assert address =~ @shape, "#{input}: #{address}"
      assert made_up(String.upcase(input)) == address
      assert made_up(" #{input} ") == address
    end

    # Another key makes others: nobody without it can tell them from real ones by working them out
    inputs = Enum.map(1..50, &"name#{&1}")
    other = SecretBox.new(<<0::256>>)
    assert Enum.count(inputs, &(made_up(&1) != made_up(&1, other))) > 25
    # Many names, many addresses
    assert inputs |> Enum.map(&made_up/1) |> Enum.uniq() |> length() > 20
  end

  test "the typed address is compared without regard to case or spaces around it" do
    assert PasswordResets.same_address?("Mia.Smith@proton.me", "mia.smith@PROTON.ME")
    assert PasswordResets.same_address?("mia@proton.me", "  mia@proton.me ")
    refute PasswordResets.same_address?("mia@proton.me", "mia@proton.de")
    refute PasswordResets.same_address?("mia@proton.me", "mia@proton.me.evil.example")
    refute PasswordResets.same_address?("mia@proton.me", "")
  end
end
