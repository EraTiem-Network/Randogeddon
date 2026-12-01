package net.eratiem.randogeddon.shared

import kotlin.test.Test
import kotlin.test.assertEquals

class KeyNamesTest {
  private val key = "APQuest"
  private val boat = "The Wind Waker"

  @Test
  fun `one world has a key, with the game's own word if it has one`() {
    assertEquals("Key to Alice", KeyNames.of(listOf("Alice"), listOf(key)))
    assertEquals("Boat to Alice", KeyNames.of(listOf("Alice"), listOf(boat)))
    // A game the table doesn't know, or a slot the tracker doesn't know yet, gets the plain word
    assertEquals("Key to Alice", KeyNames.of(listOf("Alice"), listOf(null)))
  }

  @Test
  fun `with several keys a world's key has its number, no total`() {
    assertEquals("Key 2 to Alice", KeyNames.of(listOf("Alice"), listOf(key), number = 2))
    assertEquals("Boat 1 to Alice", KeyNames.of(listOf("Alice"), listOf(boat), number = 1))
  }

  @Test
  fun `a SyncLock's key names every world, in the plural when they share one word`() {
    assertEquals("Keys to Alice and Bob", KeyNames.of(listOf("Alice", "Bob"), listOf(key, key)))
    assertEquals("Keys to Alice, Bob and Carol", KeyNames.of(listOf("Alice", "Bob", "Carol"), listOf(key, null, key)))
    assertEquals("Boats to Zed and Yan", KeyNames.of(listOf("Zed", "Yan"), listOf(boat, boat)))
    assertEquals("Keys 3 to Alice and Bob", KeyNames.of(listOf("Alice", "Bob"), listOf(key, key), number = 3))
  }

  @Test
  fun `a SyncLock of games with different words lists each word once, then the worlds`() {
    assertEquals("Key and Boat for Alice and Zed", KeyNames.of(listOf("Alice", "Zed"), listOf(key, boat)))
    assertEquals("Key and Boat for A, B and C", KeyNames.of(listOf("A", "B", "C"), listOf(key, boat, key)))
    assertEquals("Key 2 and Boat 2 for Alice and Zed", KeyNames.of(listOf("Alice", "Zed"), listOf(key, boat), number = 2))
  }

  @Test
  fun `lists read as prose`() {
    assertEquals("", KeyNames.list(emptyList()))
    assertEquals("A", KeyNames.list(listOf("A")))
    assertEquals("A and B", KeyNames.list(listOf("A", "B")))
    assertEquals("A, B and C", KeyNames.list(listOf("A", "B", "C")))
  }

  @Test
  fun `the names it makes are told apart from other items`() {
    for (name in listOf(
      "Key to Alice", "Boat to Alice", "Key 2 to Alice", "Keys to Alice and Bob", "Boats 3 to A and B",
      "Key and Boat for Alice and Zed", "Key 2 and Boat 2 for Alice and Zed",
    )) assertEquals(true, KeyNames.isKey(name), name)
    for (name in listOf("Sword", "Keystone", "Key", "Key to", "Boat Shoes", "Small Key", "Skeleton Key to the City")) {
      assertEquals(false, KeyNames.isKey(name), name)
    }
  }
}
