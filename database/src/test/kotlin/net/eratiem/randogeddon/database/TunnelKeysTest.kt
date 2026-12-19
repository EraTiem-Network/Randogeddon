package net.eratiem.randogeddon.database

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotEquals
import kotlin.test.assertTrue

class TunnelKeysTest {
  @Test
  fun `a tunnel key is the same for a slot and its password, and another for anything else`() {
    val key = minecraftTunnelKey("s3cret", "Erin-Dig")
    assertEquals(key, minecraftTunnelKey("s3cret", "Erin-Dig"))
    assertTrue(key.matches(Regex("[0-9a-f]{64}")))
    assertNotEquals(key, minecraftTunnelKey("s3cret", "Erin-HK"))
    assertNotEquals(key, minecraftTunnelKey("other", "Erin-Dig"))
    assertFalse("s3cret" in key)
  }

  @Test
  fun `a tunnel key is the HMAC-SHA256 of the slot under its password, in lowercase hex`() {
    // The same vectors as the Elixir gateway's test (elixir/apps/core/test/randogeddon/core/tunnel_keys_test.exs)
    assertEquals(
      "e9677098b77ad7038289efb53d8a69c5611485c2be67b9f38b753f7fa6884db3",
      minecraftTunnelKey("s3cret", "Erin-Dig"),
    )
    assertEquals(
      "8469c006fb99446e2c9378c4bbc1d727dbd00ba695c23d55047c4c4124243294",
      minecraftTunnelKey("p\u00e4ssw\u00f6rt", "Slot \u00dc 1"),
    )
  }
}
