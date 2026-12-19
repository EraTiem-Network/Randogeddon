defmodule Randogeddon.Core.TunnelKeysTest do
  # The tunnel's key and the legacy session ID, each as the Kotlin code defines it (TunnelKeys.kt, SessionStores.kt)
  use ExUnit.Case, async: true

  alias Randogeddon.Core.Stores.Sessions
  alias Randogeddon.Core.TunnelKeys

  test "the Minecraft tunnel's key" do
    # HMAC-SHA256 under the password of "randogeddon-minecraft-tunnel\n<slot>"; the same vectors are in the Kotlin
    # TunnelKeysTest.kt
    assert TunnelKeys.minecraft_tunnel_key("s3cret", "Erin-Dig") ==
             "e9677098b77ad7038289efb53d8a69c5611485c2be67b9f38b753f7fa6884db3"

    assert TunnelKeys.minecraft_tunnel_key("p\u00e4ssw\u00f6rt", "Slot \u00dc 1") ==
             "8469c006fb99446e2c9378c4bbc1d727dbd00ba695c23d55047c4c4124243294"

    refute TunnelKeys.minecraft_tunnel_key("s3cret", "Erin-HK") == TunnelKeys.minecraft_tunnel_key("s3cret", "Erin-Dig")
  end

  test "the legacy session ID" do
    assert Sessions.legacy_session_id("23018521088033805910") == "s-23018521088033805910"
    assert Sessions.legacy_session_id("--My Seed__42!!") == "s-my-seed-42"
    assert Sessions.legacy_session_id(String.duplicate("A", 50)) == "s-" <> String.duplicate("a", 38)
  end
end
