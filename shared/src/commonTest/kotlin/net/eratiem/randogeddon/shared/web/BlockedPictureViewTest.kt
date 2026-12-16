package net.eratiem.randogeddon.shared.web

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedNeed
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.BlockedStep

/** The Blocked check's picture in its frame (0.25.8, the old app's manage/BlockedPictureView.kt): views and lines. */
class BlockedPictureViewTest {
  private fun step(
    slot: String,
    state: BlockedState,
    location: String? = null,
    by: BlockedBy? = null,
    vararg needs: BlockedNeed,
  ) = BlockedStep(slot.length, slot, "Game of $slot", location, state, by, needs.toList())

  private fun need(item: String, vararg at: BlockedStep) = BlockedNeed(item, 1, "Owner", at.toList(), at.size)

  /** A check waiting for both of two items, each at a check its slot reaches now. */
  private val both = step(
    "Alice", BlockedState.BLOCKED, "Heart", BlockedBy.ALL,
    need("Claw", step("Bob", BlockedState.REACHABLE, "Cave")),
    need("Wheel", step("Carol", BlockedState.REACHABLE, "Tower")),
  )

  @Test
  fun `a small picture starts whole at the frame's start, a frame it is given has it in the middle`() {
    val picture = blockedPicture(both)
    val start = pictureStart(picture, 2000f)
    assertEquals(PictureView(1f, 0f, 0f), start.view)
    assertEquals(picture.height.coerceIn(PictureFrame.FRAME_LEAST, PictureFrame.FRAME_MOST), start.height)
    val given = pictureStart(picture, 2000f, 1000f)
    assertEquals(1000f, given.height)
    assertEquals((2000f - picture.width) / 2, given.view.x)
    assertEquals((1000f - picture.height) / 2, given.view.y)
  }

  @Test
  fun `a wide picture starts at 70 percent and is kept on the frame`() {
    val picture = blockedPicture(both)
    val narrow = pictureStart(picture, picture.width / 4)
    assertEquals(PictureFrame.START_LEAST, narrow.view.scale)
    assertEquals(0f, narrow.view.x)
    // Moved past its end: kept covering the frame
    val kept = keepPicture(PictureView(1f, -10_000f, 0f), 100f, 100f, picture.width, picture.height)
    assertEquals(100f - picture.width, kept.x)
    assertEquals(1f, pictureFitScale(10_000f, 10_000f, picture.width, picture.height))
    val zoomed = pictureZoomed(PictureView(1f, 0f, 0f), 2f, 0f, 0f, 100f, 100f, picture.width, picture.height, false)
    assertEquals(2f, zoomed.scale)
    assertEquals(0f, zoomed.x)
  }

  @Test
  fun `lines are rounded at their corners, stop short of their arrow, and leave room for the words`() {
    val points = listOf(MapPoint(0f, 0f), MapPoint(20f, 0f), MapPoint(20f, 30f), MapPoint(50f, 30f))
    val path = linkPath(points, floatArrayOf(0f, 5f, 5f, 0f))
    assertEquals("M0 0L15 0Q20 0 20 5L20 25Q20 30 25 30L47 30", path)
    assertEquals("M10 5L4 1.5L4 8.5Z", arrowPath(MapPoint(10f, 5f)))
    assertEquals("", linkPath(listOf(MapPoint(0f, 0f)), floatArrayOf(0f)))
    val picture = blockedPicture(both)
    val lines = PictureLineView(picture)
    assertEquals(picture.links.size, lines.radii.size)
    assertTrue(lines.radii.all { it.isEmpty() || (it.first() == 0f && it.last() == 0f) })
    // The check waiting for both items has its "all of" beside it
    val start = picture.boxes.indexOfFirst { it.start }
    assertEquals(BlockedBy.ALL, picture.fork(start))
    assertEquals(picture.boxes.size, lines.words.size)
    assertTrue(picture.boxes.indices.filter { picture.fork(it) == null }.all { lines.words[it] == 0f })
    assertTrue(pictureMeets(MapRect(0f, 0f, 10f, 10f), MapRect(12f, 0f, 5f, 5f), grow = 2f))
  }
}
