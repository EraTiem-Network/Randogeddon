package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import net.eratiem.randogeddon.shared.web.BlockedLineKind.AGAIN
import net.eratiem.randogeddon.shared.web.BlockedLineKind.CHECK
import net.eratiem.randogeddon.shared.web.BlockedLineKind.CHECKED
import net.eratiem.randogeddon.shared.web.BlockedLineKind.CUT
import net.eratiem.randogeddon.shared.web.BlockedLineKind.HEADING
import net.eratiem.randogeddon.shared.web.BlockedLineKind.ITEM
import net.eratiem.randogeddon.shared.web.BlockedLineKind.MORE
import net.eratiem.randogeddon.shared.web.BlockedLineKind.MORE_PLACES
import net.eratiem.randogeddon.shared.web.BlockedLineKind.NEEDS
import net.eratiem.randogeddon.shared.web.BlockedLineKind.NOT_FOLLOWED
import net.eratiem.randogeddon.shared.web.BlockedLineKind.OTHER_ITEMS
import net.eratiem.randogeddon.shared.web.BlockedLineKind.PLACE
import net.eratiem.randogeddon.shared.web.BlockedLineKind.REACHABLE

/**
 * What blocks a check, as the section draws it: the chain's lines with their depths and kinds, and the summary under
 * it (how many items away, with which slots the next steps are), in both languages.
 */
class BlockedChecksTest {
  private fun step(
    slot: String,
    state: BlockedState,
    location: String? = null,
    by: BlockedBy? = null,
    needs: List<BlockedNeed> = emptyList(),
    more: Int = 0,
    enough: Boolean = true,
    note: BlockedNote? = null,
  ) = BlockedStep(slot.length, slot, "Game of $slot", location, state, by, needs, more, enough, note)

  private fun reachable(slot: String) = step(slot, BlockedState.REACHABLE)

  private fun blocked(slot: String, vararg needs: BlockedNeed, by: BlockedBy = BlockedBy.ANY, location: String? = null) =
    step(slot, BlockedState.BLOCKED, location, by, needs.toList())

  private fun need(item: String, vararg at: BlockedStep, copies: Int = at.size, flags: Int = 1) =
    BlockedNeed(item, flags, "Owner", at.toList(), copies)

  /** The mockup's chain: Crystal_Heart of Alice-HK, three items away, the next step with Alice-Celeste. */
  private val mockup = blocked(
    "Alice-HK",
    need("Mantis_Claw", blocked("Bob-Timespinner", need("Timespinner Wheel", blocked("Carol-RoR2", need("Jetpack", reachable("Alice-Celeste")))))),
    location = "Crystal_Heart",
  )

  @Test
  fun `a chain of single items is one line each, one level deeper each, down to the slot that can reach it now`() {
    val lines = blockedLines(mockup)
    assertEquals(listOf(CHECK, NEEDS, NEEDS, NEEDS, REACHABLE), lines.map { it.kind })
    assertEquals(listOf(0, 1, 2, 3, 4), lines.map { it.depth })
    assertEquals(listOf("Alice-HK", "Bob-Timespinner", "Carol-RoR2", "Alice-Celeste", "Alice-Celeste"), lines.map { it.slot })
    assertEquals(listOf(null, "Mantis_Claw", "Timespinner Wheel", "Jetpack", null), lines.map { it.item })
    assertEquals("Crystal_Heart", lines.first().check)
    assertEquals(BlockedState.BLOCKED, lines.first().state)
    // "needs" of the asked check, "that check needs" further down
    assertEquals(listOf(false, false, true, true), lines.take(4).map { it.further })
    assertEquals(listOf("Game of Alice-HK", "Game of Bob-Timespinner"), lines.take(2).map { it.game })

    val summary = blockedSummary(mockup)
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 3, true, listOf("Alice-Celeste")), summary)
    assertEquals("Crystal_Heart is 3 items away. The next step is with Alice-Celeste.", blockedSummaryText(mockup, English.sessionAdmin))
    assertEquals(
      "Crystal_Heart ist 3 Items entfernt. Der nächste Schritt liegt bei Alice-Celeste.",
      blockedSummaryText(mockup, German.sessionAdmin),
    )
  }

  @Test
  fun `every way, several items get a heading, several copies their places, and what isn't named a line of its own`() {
    val top = step(
      "Alice", BlockedState.BLOCKED, "Door", BlockedBy.ANY,
      listOf(
        // Bob's check needs the shield and more besides
        need("Sword", step("Bob", BlockedState.BLOCKED, by = BlockedBy.ALL, needs = listOf(need("Shield", reachable("Carol"))), enough = false)),
        // Three copies still to come, two of them named
        need("Lamp", reachable("Dave"), step("Erin", BlockedState.UNKNOWN, note = BlockedNote.LOOP), copies = 3),
      ),
      more = 1,
    )
    val lines = blockedLines(top, all = true)
    assertEquals(
      listOf(
        CHECK to 0, HEADING to 1, NEEDS to 2, HEADING to 3, NEEDS to 4, REACHABLE to 5,
        NEEDS to 2, PLACE to 3, REACHABLE to 4, PLACE to 3, NOT_FOLLOWED to 4, MORE to 3, MORE to 2,
      ),
      lines.map { it.kind to it.depth },
    )
    // One is enough of the two; Bob's check needs all of its items, and more
    assertEquals(BlockedBy.ANY to true, lines[1].by to lines[1].enough)
    assertEquals(Triple(BlockedBy.ALL, false, true), Triple(lines[3].by, lines[3].enough, lines[3].further))
    // Under a heading, without "needs"
    assertEquals(listOf(true, true, true), listOf(lines[2].listed, lines[4].listed, lines[6].listed))
    // The lamp: no place on its own line, three copies; its places, the loop, the copy not named, the item not named
    assertEquals(Triple(null, 3, "Lamp"), Triple(lines[6].slot, lines[6].count, lines[6].item))
    assertEquals(listOf("Dave", "Erin"), listOf(lines[7].slot, lines[9].slot))
    assertEquals(BlockedNote.LOOP, lines[10].note)
    assertEquals(listOf(1, 1), listOf(lines[11].count, lines[12].count))

    // The nearest is the lamp at Dave's, one item; not exact (a copy and an item not named might be nearer). The next
    // step is where the short form ends: the lamp, not the sword after it
    val summary = blockedSummary(top)
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 1, false, listOf("Dave")), summary)
    assertEquals(
      "Door is about 1 item away. The next step is with Dave.",
      blockedSummaryText(top, English.sessionAdmin),
    )
    assertEquals(
      "Door ist etwa 1 Item entfernt. Der nächste Schritt liegt bei Dave.",
      blockedSummaryText(top, German.sessionAdmin),
    )
    // The short form takes that way too: the lamp, though the sword comes first in the answer
    val short = blockedLines(top)
    assertEquals(listOf(CHECK, NEEDS, REACHABLE, MORE_PLACES, OTHER_ITEMS), short.map { it.kind })
    assertEquals("Lamp" to "Dave", short[1].item to short[1].slot)
  }

  @Test
  fun `all of several items add up, each to its nearest place`() {
    val top = blocked(
      "Alice",
      need("Boots", reachable("Xena")),
      need("Rope", blocked("Yuri", need("Hook", reachable("Zoe"), blocked("Bob", need("Gem", reachable("Carol")))))),
      by = BlockedBy.ALL,
      location = "Cliff",
    )
    // The next steps: where the short form ends, each needed item at its nearest place (the hook at Zoe's, not Bob's)
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 3, true, listOf("Xena", "Zoe")), blockedSummary(top))
    assertEquals(
      "Cliff is 3 items away. The next steps are with Xena and Zoe.",
      blockedSummaryText(top, English.sessionAdmin),
    )
    // Every way: the hook's two places below it
    assertEquals(listOf(CHECK, HEADING, NEEDS, REACHABLE, NEEDS, NEEDS, PLACE), blockedLines(top, all = true).take(7).map { it.kind })
    // The short form: both needed items still shown, the hook at its first place on its own line
    assertEquals(
      listOf(CHECK, HEADING, NEEDS, REACHABLE, NEEDS, NEEDS, REACHABLE, MORE_PLACES),
      blockedLines(top).map { it.kind },
    )
  }

  @Test
  fun `the short form follows the first of items equally near, any one of which is enough, with a line for the others`() {
    val top = blocked(
      "Alice",
      need("Sword", reachable("Bob")), need("Axe", reachable("Carol")), need("Club", reachable("Dave")),
      location = "Door",
    )
    val lines = blockedLines(top)
    // No heading over the one item shown: it reads as the mockup's chain
    assertEquals(listOf(CHECK to 0, NEEDS to 1, REACHABLE to 2, OTHER_ITEMS to 1), lines.map { it.kind to it.depth })
    assertEquals(Triple("Sword", "Bob", false), Triple(lines[1].item, lines[1].slot, lines[1].listed))
    assertEquals(2, lines[3].count)
    assertEquals("+ 2 other items would do as well", English.sessionAdmin.blockedOtherItems(lines[3].count))
    assertEquals("+ 2 weitere Items würden es auch tun", German.sessionAdmin.blockedOtherItems(lines[3].count))
    // Items not named count among the others
    val more = step("Alice", BlockedState.BLOCKED, "Door", BlockedBy.ANY, listOf(need("Sword", reachable("Bob"))), more = 3)
    assertEquals(listOf(CHECK, NEEDS, REACHABLE, OTHER_ITEMS), blockedLines(more).map { it.kind })
    assertEquals(3, blockedLines(more).last().count)
    // Every way: all three under their heading; the summary the same either way, its next step where the short form ends
    assertEquals(listOf(CHECK, HEADING, NEEDS, REACHABLE, NEEDS, REACHABLE, NEEDS, REACHABLE), blockedLines(top, all = true).map { it.kind })
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 1, true, listOf("Bob")), blockedSummary(top))
  }

  @Test
  fun `the short form follows an item's nearest place, with a line for its other copies`() {
    val top = blocked(
      "Alice",
      need("Lamp", blocked("Dave", need("Oil", reachable("Erin"))), reachable("Fay"), reachable("Gus"), reachable("Hal")),
      location = "Cave",
    )
    val lines = blockedLines(top)
    assertEquals(
      listOf(CHECK to 0, NEEDS to 1, REACHABLE to 2, MORE_PLACES to 2),
      lines.map { it.kind to it.depth },
    )
    // The nearest place on the item's own line, as "needs Lamp → lies in Fay" (Dave's copy, first in the answer, is an
    // item further away)
    assertEquals("Lamp" to "Fay", lines[1].item to lines[1].slot)
    assertEquals(3, lines.last().count)
    assertEquals("+ 3 more places", English.sessionAdmin.blockedMorePlaces(3))
    assertEquals("+ 3 weitere Orte", German.sessionAdmin.blockedMorePlaces(3))
    // Every way: each of the four places below the item
    assertEquals(
      listOf(CHECK, NEEDS, PLACE, NEEDS, REACHABLE, PLACE, REACHABLE, PLACE, REACHABLE, PLACE, REACHABLE),
      blockedLines(top, all = true).map { it.kind },
    )
    // The summary tells the same way: the lamp at Fay's, one item
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 1, true, listOf("Fay")), blockedSummary(top))
  }

  @Test
  fun `the short form shows every item that is needed`() {
    val top = blocked("Alice", need("Boots", reachable("Xena")), need("Rope", reachable("Yuri")), by = BlockedBy.ALL, location = "Cliff")
    assertEquals(listOf(CHECK, HEADING, NEEDS, REACHABLE, NEEDS, REACHABLE), blockedLines(top).map { it.kind })
    assertEquals(blockedLines(top, all = true), blockedLines(top))
  }

  @Test
  fun `a check with no way known ends its branch, and the summary says nothing can be done now`() {
    for (by in listOf(BlockedBy.UNCLEAR, BlockedBy.NEVER)) {
      val top = step("Alice", BlockedState.BLOCKED, "Door", by)
      val lines = blockedLines(top)
      assertEquals(listOf(CHECK to 0, HEADING to 1), lines.map { it.kind to it.depth })
      assertEquals(by, lines[1].by)
      assertEquals(BlockedSummary(BlockedState.BLOCKED, null, false, emptyList()), blockedSummary(top))
      assertEquals("No way to Door can be told now. Nothing can be done for it now.", blockedSummaryText(top, English.sessionAdmin))
    }
    // An item with no copy known still to come
    val ghost = blocked("Alice", need("Ghost", copies = 0), location = "Door")
    assertEquals(listOf(CHECK, NEEDS), blockedLines(ghost).map { it.kind })
    assertEquals(0, blockedLines(ghost)[1].count)
    assertEquals(null, blockedSummary(ghost).items)
    // Not followed: why
    val late = step("Alice", BlockedState.UNKNOWN, "Door", note = BlockedNote.TIME)
    assertEquals(listOf(CHECK, NOT_FOLLOWED), blockedLines(late).map { it.kind })
    assertEquals(BlockedNote.TIME, blockedLines(late)[1].note)
  }

  @Test
  fun `a check reachable or checked already is its own line, and the summary says so`() {
    val now = step("Alice", BlockedState.REACHABLE, "Door")
    assertEquals(listOf(CHECK), blockedLines(now).map { it.kind })
    assertEquals("Alice can reach Door now.", blockedSummaryText(now, English.sessionAdmin))
    assertEquals("Alice kann Door jetzt erreichen.", blockedSummaryText(now, German.sessionAdmin))
    val done = step("Alice", BlockedState.CHECKED, "Door")
    assertEquals(listOf(CHECK), blockedLines(done).map { it.kind })
    assertEquals("Door is checked already.", blockedSummaryText(done, English.sessionAdmin))
    // A checked place further down ends its branch
    val further = blocked("Alice", need("Key", step("Bob", BlockedState.CHECKED)), location = "Door")
    assertEquals(listOf(CHECK, NEEDS, CHECKED), blockedLines(further).map { it.kind })
  }

  @Test
  fun `a long chain is cut, with a line saying it goes on`() {
    var chain: BlockedStep = reachable("Last")
    repeat(10) { chain = blocked("Slot $it", need("Item $it", chain)) }
    // The asked check, ten items, the slot that can reach the last
    assertEquals(12, blockedLines(chain).size)
    val cut = blockedLines(chain, max = 4)
    assertEquals(listOf(CHECK, NEEDS, NEEDS, NEEDS, CUT), cut.map { it.kind })
    assertEquals(0, cut.last().depth)
    // The summary goes by the whole chain
    assertEquals(10, blockedSummary(chain).items)
  }

  private fun asked(need: BlockedNeed, placed: Int = need.copies) = BlockedItemStep(5, "Alice", "Game of Alice", need, placed)

  @Test
  fun `an item asked about is a line of its own, then its places and what blocks them`() {
    val top = asked(need("Glass Key", blocked("Bob", need("Rope", reachable("Carol"))), reachable("Dave"), copies = 3), placed = 4)
    val lines = blockedItemLines(top)
    // The short form: the nearest place (Dave's, reachable now), a line for the other copies
    assertEquals(listOf(ITEM to 0, PLACE to 1, REACHABLE to 2, MORE_PLACES to 1), lines.map { it.kind to it.depth })
    assertEquals(Triple("Glass Key", "Alice", 3), Triple(lines[0].item, lines[0].slot, lines[0].count))
    assertEquals(4 to 1, lines[0].placed to lines[0].flags)
    assertEquals("Dave", lines[1].slot)
    assertEquals(2, lines.last().count)
    // Every way: each place, and the copy not named
    assertEquals(listOf(ITEM, PLACE, NEEDS, REACHABLE, PLACE, REACHABLE, MORE), blockedItemLines(top, all = true).map { it.kind })
    assertEquals(1, blockedItemLines(top, all = true).last().count)
    // Dave can collect a copy now: the way the short form draws
    assertEquals(
      "A copy of Glass Key can be collected now. The next step is with Dave.",
      blockedItemSummaryText(top, English.sessionAdmin),
    )
    assertEquals(
      "Ein Exemplar von Glass Key lässt sich jetzt einsammeln. Der nächste Schritt liegt bei Dave.",
      blockedItemSummaryText(top, German.sessionAdmin),
    )
    // One copy, behind an item
    val one = asked(need("Glass Key", blocked("Bob", need("Rope", reachable("Carol")))))
    assertEquals("Glass Key is 1 item away. The next step is with Carol.", blockedItemSummaryText(one, English.sessionAdmin))
    assertEquals(listOf(ITEM, PLACE, NEEDS, REACHABLE), blockedItemLines(one).map { it.kind })
  }

  @Test
  fun `of three copies the short form and the summary take the nearest, not the first in the answer`() {
    // The first copy's check needs all of three items, chains behind two of them; the second is two items away, the
    // third one item
    val far = step(
      "Bob", BlockedState.BLOCKED, "Tower", BlockedBy.ALL,
      listOf(
        need("Rope", blocked("Carol", need("Hook", reachable("Dave")))),
        need("Lamp", blocked("Erin", need("Oil", reachable("Fay")))),
        need("Map", reachable("Gus")),
      ),
    )
    val middle = blocked("Hal", need("Torch", blocked("Ivy", need("Coal", reachable("Jo")))))
    val near = blocked("Kim", need("Spade", reachable("Lu")))
    val top = asked(need("Glass Key", far, middle, near))
    val lines = blockedItemLines(top)
    assertEquals(listOf(ITEM to 0, PLACE to 1, NEEDS to 2, REACHABLE to 3, MORE_PLACES to 1), lines.map { it.kind to it.depth })
    assertEquals(Triple("Kim", "Spade", "Lu"), Triple(lines[1].slot, lines[2].item, lines[2].slot))
    assertEquals(2, lines.last().count)
    // The summary tells that same way, and names where it ends
    assertEquals("Glass Key is 1 item away. The next step is with Lu.", blockedItemSummaryText(top, English.sessionAdmin))
    // The picture alike: Kim's check in the first column, the others as "+ 2 more places"
    val picture = blockedItemPicture(top)
    assertEquals(listOf("Kim"), picture.items.first().to.map { picture.boxes[it].slotName })
    assertEquals(2, picture.items.first().morePlaces)
    assertEquals(listOf("Glass Key", "Spade"), picture.items.map { it.item })
    // A check whose items any one of which is enough: the near one, though the far one comes first
    val check = blocked("Alice", need("Key", far), need("Spade", reachable("Lu")), location = "Door")
    assertEquals(listOf("Spade"), blockedLines(check).filter { it.kind == NEEDS }.map { it.item })
    assertEquals(listOf("Spade"), blockedPicture(check).items.map { it.item })
    assertEquals("Door is 1 item away. The next step is with Lu.", blockedSummaryText(check, English.sessionAdmin))
    // Every way keeps the answer's order
    assertEquals(listOf("Bob", "Hal", "Kim"), blockedItemLines(top, all = true).filter { it.kind == PLACE }.map { it.slot })
  }

  @Test
  fun `an item all found or not in the seed is its line alone, and the summary says which`() {
    val found = asked(need("Lamp", copies = 0), placed = 2)
    assertEquals(listOf(ITEM), blockedItemLines(found).map { it.kind })
    assertEquals(0 to 2, blockedItemLines(found)[0].count to blockedItemLines(found)[0].placed)
    assertEquals("Every copy of Lamp for Alice is found already.", blockedItemSummaryText(found, English.sessionAdmin))
    assertEquals("Alle Exemplare von Lamp für Alice sind schon gefunden.", blockedItemSummaryText(found, German.sessionAdmin))
    val none = asked(need("Lamp", copies = 0), placed = 0)
    assertEquals(0, blockedItemLines(none)[0].placed)
    assertEquals("Lamp isn't in this seed for Alice.", blockedItemSummaryText(none, English.sessionAdmin))
    assertEquals("Lamp kommt in diesem Seed für Alice nicht vor.", blockedItemSummaryText(none, German.sessionAdmin))
    // Copies still to come but none named: where they lie isn't known
    val unknown = asked(need("Lamp", copies = 2), placed = 2)
    assertEquals(listOf(ITEM to 0, MORE to 1), blockedItemLines(unknown).map { it.kind to it.depth })
    assertEquals("No way to Lamp can be told now. Nothing can be done for it now.", blockedItemSummaryText(unknown, English.sessionAdmin))
  }

  @Test
  fun `an item's long chain is cut, with a line saying it goes on`() {
    var chain: BlockedStep = reachable("Last")
    repeat(10) { chain = blocked("Slot $it", need("Item $it", chain)) }
    val top = asked(need("Gem", chain))
    // The item, its place, ten items, the slot that can reach the last
    assertEquals(13, blockedItemLines(top).size)
    assertEquals(listOf(ITEM, PLACE, NEEDS, NEEDS, CUT), blockedItemLines(top, max = 4).map { it.kind })
  }

  /** [this] as the answer numbers it ([BlockedStep.ref]). */
  private fun BlockedStep.numbered(n: Int) = copy(ref = n)

  /** Where the chain comes to [step] again: its stub (its slot, check, state and number only). */
  private fun again(step: BlockedStep) =
    BlockedStep(step.slot, step.slotName, step.game, step.location, step.state, ref = step.ref, again = true)

  /** Carol's crank, behind the oil at Dave's well, which Dave can reach now. */
  private val crank = blocked("Carol", need("Oil", step("Dave", BlockedState.REACHABLE, "Well").numbered(1)), location = "Crank").numbered(2)

  @Test
  fun `a check the chain comes to again stands once with its chain, then a line saying it is followed above`() {
    // Both gems behind a lever at the crank: the pool's way comes to it as a stub
    val altar = blocked("Bob", need("Lever", crank), location = "Altar").numbered(3)
    val pool = blocked("Erin", need("Lever", again(crank)), location = "Pool").numbered(4)
    val gate = step("Alice", BlockedState.BLOCKED, "Gate", BlockedBy.ALL, listOf(need("Red Gem", altar), need("Blue Gem", pool))).numbered(5)
    for (all in listOf(false, true)) {
      val lines = blockedLines(gate, all)
      assertEquals(
        listOf(CHECK to 0, HEADING to 1, NEEDS to 2, NEEDS to 3, NEEDS to 4, REACHABLE to 5, NEEDS to 2, NEEDS to 3, AGAIN to 4),
        lines.map { it.kind to it.depth },
      )
      // The crank's chain once; the lever at the pool names where it lies, as any place, the line below it the crank
      assertEquals(1, lines.count { it.item == "Oil" })
      assertEquals("Lever" to "Crank", lines[7].item to lines[7].check)
      assertEquals(Triple("Carol", "Game of Carol", "Crank"), Triple(lines[8].slot, lines[8].game, lines[8].check))
    }
    // The summary counts through the stub as through the chain written out twice (a logic of before)
    fun crankAgain() = blocked("Carol", need("Oil", step("Dave", BlockedState.REACHABLE, "Well")), location = "Crank")
    val before = step(
      "Alice", BlockedState.BLOCKED, "Gate", BlockedBy.ALL,
      listOf(
        need("Red Gem", blocked("Bob", need("Lever", crankAgain()), location = "Altar")),
        need("Blue Gem", blocked("Erin", need("Lever", crankAgain()), location = "Pool")),
      ),
    )
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 6, true, listOf("Dave")), blockedSummary(gate))
    assertEquals(blockedSummary(before), blockedSummary(gate))
    assertEquals("Gate is 6 items away. The next step is with Dave.", blockedSummaryText(gate, English.sessionAdmin))
    // Written out twice before, once now
    assertEquals(2, blockedLines(before, all = true).count { it.item == "Oil" })
  }

  @Test
  fun `the short form writes a check out where it comes to it first, though the answer has it in full elsewhere`() {
    // The answer has the crank in full under the tower's rope; the lamp, the nearer way, lies at it as a stub
    val tower = blocked("Bob", need("Rope", crank), location = "Tower").numbered(3)
    val door = blocked("Alice", need("Sword", tower), need("Lamp", again(crank)), location = "Door").numbered(4)
    val short = blockedLines(door)
    assertEquals(listOf(CHECK to 0, NEEDS to 1, NEEDS to 2, REACHABLE to 3, OTHER_ITEMS to 1), short.map { it.kind to it.depth })
    assertEquals(listOf("Lamp", "Oil"), short.filter { it.kind == NEEDS }.map { it.item })
    assertEquals("Crank", short[1].check)
    // Every way: in full where the answer has it, under the lamp the line saying so
    val all = blockedLines(door, all = true)
    assertEquals(listOf(CHECK, HEADING, NEEDS, NEEDS, NEEDS, REACHABLE, NEEDS, AGAIN), all.map { it.kind })
    assertEquals("Lamp" to 3, all[6].item to all[7].depth)
    // The summary takes the lamp's way through the stub: two items, the next step at Dave's
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 2, true, listOf("Dave")), blockedSummary(door))
  }

  @Test
  fun `a stub the answer has no full step for ends its branch at its own line`() {
    val lost = BlockedStep(3, "Bob", "Game of Bob", "Altar", BlockedState.BLOCKED, ref = 9, again = true)
    val top = blocked("Alice", need("Key", lost), location = "Door").numbered(1)
    for (all in listOf(false, true)) assertEquals(listOf(CHECK, NEEDS), blockedLines(top, all).map { it.kind })
    assertEquals(BlockedSummary(BlockedState.BLOCKED, null, false, emptyList()), blockedSummary(top))
    // Reachable, it ends as any reachable place
    val near = blocked("Alice", need("Key", BlockedStep(3, "Bob", "Game of Bob", "Altar", BlockedState.REACHABLE, ref = 9, again = true)))
    assertEquals(listOf(CHECK, NEEDS, REACHABLE), blockedLines(near).map { it.kind })
    assertEquals(1, blockedSummary(near).items)
  }

  /** 40 levels, each check opened by either of two items that both lie at the next check (the second as a stub). */
  private val wide: BlockedStep = run {
    var next = step("Slot 40", BlockedState.REACHABLE, "Check 40").numbered(41)
    for (k in 39 downTo 0) next = blocked("Slot $k", need("Left $k", next), need("Right $k", again(next)), location = "Check $k").numbered(k + 1)
    next
  }

  @Test
  fun `an answer with many stubs to one check is walked once a check`() {
    // Walked as a tree, the work would double at each level
    assertEquals(BlockedSummary(BlockedState.BLOCKED, 40, true, listOf("Slot 40")), blockedSummary(wide))
    val all = blockedLines(wide, all = true, max = MAX_BLOCKED_LINES_FULL)
    // The check, then per level the heading, both items and the line saying the next check is followed above; the
    // last check reachable, under both items of the level before
    assertEquals(162, all.size)
    assertEquals(39, all.count { it.kind == AGAIN })
    assertEquals(List(40) { "Left $it" }, all.filter { it.kind == NEEDS && it.item!!.startsWith("Left") }.map { it.item })
    // The short form: the first of the two at each level, a line for the other
    val short = blockedLines(wide, max = MAX_BLOCKED_LINES_FULL)
    assertEquals(1 + 40 * 2 + 1, short.size)
    assertEquals(40, short.count { it.kind == OTHER_ITEMS })
    // Cut as any chain
    val cut = blockedLines(wide, all = true, max = 20)
    assertEquals(21, cut.size)
    assertEquals(CUT, cut.last().kind)
  }

  @Test
  fun `names are listed as prose in each language`() {
    assertEquals("", namesList(emptyList(), "and"))
    assertEquals("Alice", namesList(listOf("Alice"), "and"))
    assertEquals("Alice and Bob", namesList(listOf("Alice", "Bob"), English.sessionAdmin.blockedAnd))
    assertEquals("Alice, Bob und Carol", namesList(listOf("Alice", "Bob", "Carol"), German.sessionAdmin.blockedAnd))
    assertTrue(English.sessionAdmin.blockedHeading(BlockedBy.ANY, true, further = true).startsWith("that check"))
  }
}
