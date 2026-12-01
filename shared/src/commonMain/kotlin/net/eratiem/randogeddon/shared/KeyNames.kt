package net.eratiem.randogeddon.shared

/**
 * How the keys of Lockageddon (and World Locks) are named on Randogeddon's pages: `Key to Alice`; a game may have its
 * own word (The Wind Waker's `Boat`), with its plural. English everywhere, like every item name (the owner on
 * 2026-12-01). The same table is `KEY_WORDS` in `apworlds/lockageddon/__init__.py`, where it names the items the game
 * clients see (`Boat 3`): change both together.
 */
object KeyNames {
  /** A game's word for a key, singular and plural. */
  data class Word(val one: String, val many: String)

  val DEFAULT = Word("Key", "Keys")

  /** Game name -> its own word. Each further word is the owner's to give, never guessed. */
  val WORDS: Map<String, Word> = mapOf("The Wind Waker" to Word("Boat", "Boats"))

  fun word(game: String?): Word = WORDS[game] ?: DEFAULT

  /** [names] as prose: `A`, `A and B`, `A, B and C`. */
  fun list(names: List<String>): String = when (names.size) {
    0 -> ""
    1 -> names[0]
    else -> names.dropLast(1).joinToString(", ") + " and " + names.last()
  }

  /**
   * The name of a key that opens the slots [slots], whose games are [games] (the same order). [number] is its place
   * among its slots' keys (1-based) when they have several, `null` when it is the only one:
   * - one slot: `Key to Alice`, with a number `Key 2 to Alice`
   * - several slots of one word: `Keys to Alice and Bob` (`Keys 2 to Alice and Bob`)
   * - several slots with different words: `Key and Boat for Alice and Bob` (`Key 2 and Boat 2 for ...`): each word
   *   once, in the order of the slots, then the slots
   */
  fun of(slots: List<String>, games: List<String?>, number: Int? = null): String {
    val words = games.map(::word).distinct()
    fun numbered(word: String) = if (number == null) word else "$word $number"
    return when {
      slots.size <= 1 -> "${numbered(words.firstOrNull()?.one ?: DEFAULT.one)} to ${list(slots)}"
      words.size == 1 -> "${numbered(words[0].many)} to ${list(slots)}"
      else -> "${list(words.map { numbered(it.one) })} for ${list(slots)}"
    }
  }

  private val NAME: Regex by lazy {
    val words = (WORDS.values.flatMap { listOf(it.one, it.many) } + DEFAULT.one + DEFAULT.many).distinct().joinToString("|")
    val one = "(?:$words)(?: \\d+)?"
    Regex("^$one(?:(?:, | and )$one)* (?:to|for) .")
  }

  /** Whether [itemName] is a key as [of] names it (the web app shows these as keys). */
  fun isKey(itemName: String): Boolean = NAME.containsMatchIn(itemName)
}
