package net.eratiem.randogeddon.gateway

import java.io.File
import kotlin.test.Test
import net.eratiem.randogeddon.shared.PackItemNode
import net.eratiem.randogeddon.shared.web.packItemCellCount
import org.junit.Assume.assumeTrue

/**
 * A real PopTracker pack read as the gateway reads one: for trying the reader on a pack an Administrator uploaded,
 * which is never in the repository (nothing of a real pack is). Runs only with the environment variable `REAL_PACK`
 * set to the pack's zip (`REAL_PACK=/path/to/pack.zip ./gradlew :gateway:test --tests '*RealPackTest'`), else it is
 * skipped. Its report goes to `build/real-pack-report.txt` of the module (and to the test's output): per variant the
 * maps (image, size, square size, places), the locations and sections read, the ID table, what of it names no section
 * and its keys' names without a number, the tabs with their maps, the item grid in counts (items, cells, codes, images,
 * node kinds of each tree), and the notes.
 *
 * The game's real locations aren't at hand here: a stand-in table of the pack's own ID table's IDs (`L<id>` each)
 * tries the way by ID from end to end. The way by name needs the game's locations (the gateway's own, live).
 * With `REAL_PACK_RUN` set to a folder, the copy PopTracker would run on ([runCopy]) is written there too.
 */
class RealPackTest {
  @Test
  fun `a real pack's maps, places and ID table, as a report`() {
    val path = System.getenv("REAL_PACK")?.ifBlank { null }
    assumeTrue("REAL_PACK names no pack's zip", path != null)
    val pack = readPack(File(path!!).readBytes())
    val out = StringBuilder()
    out.appendLine("Pack: root '${pack.root}', ${pack.files.size} files, ${pack.texts.size} JSON and Lua files read")
    out.appendLine("Variants: ${pack.variants.joinToString { "'${it.key}'" }}")
    for (variant in pack.variants) {
      val table = pack.idTables(variant.key).flatMap { it.entries }.map { it.first }.toSet().associateBy { "L$it" }
      out.appendLine()
      out.appendLine("== Variant '${variant.key}' (stand-in table: ${table.size} IDs)")
      val layout = pack.layout(variant.key, table)
      val images = pack.read(layout.maps.mapNotNull { it.image }.toSet(), MAX_PACK_IMAGE)
      out.appendLine("Maps: ${layout.maps.size}")
      layout.maps.forEachIndexed { i, map ->
        val bytes = map.image?.let { images[it] }
        val info = bytes?.let(::imageInfo)
        val outside = info?.let { size -> map.places.count { it.x < 0 || it.y < 0 || it.x > size.width || it.y > size.height } }
        out.appendLine(
          "  $i. '${map.name}': image ${map.image ?: "not found"}" +
            (if (map.image != null) " (${if (bytes == null) "not read" else info?.let { "${it.type} ${it.width} x ${it.height}" } ?: "not taken"})" else "") +
            ", squares ${map.size} (border ${map.border}), ${map.places.size} places, ${map.places.sumOf { it.checks.size }} checks" +
            (outside?.let { ", $it places outside the image" } ?: ""),
        )
      }
      out.appendLine("Locations read: ${layout.locationsRead}, sections read: ${layout.sectionsRead}")
      out.appendLine(
        "ID table: ${layout.idEntries} entries (${layout.idStrings} @ strings); ${layout.idResolved} entries name only sections " +
          "found alone, ${layout.idEntries - layout.idResolved} don't; ${layout.idUnresolved.size} strings not found or not one alone",
      )
      layout.idUnresolved.take(10).forEach { out.appendLine("  $it") }
      out.appendLine("ID table's key names without a number: ${layout.idNames.size}")
      layout.idNames.forEach { out.appendLine("  $it") }
      out.appendLine("Placed: ${layout.placed} of ${layout.locations}; sections without a check found: ${layout.unmatched}")
      out.appendLine(
        "Tabs: ${layout.tabs.size}, showing ${layout.tabs.flatMap { it.maps }.toSet().size} of ${layout.maps.size} maps" +
          " (${layout.tabs.count { it.maps.size == 1 }} of them one map each)",
      )
      layout.tabs.forEach { out.appendLine("  '${it.title}': ${it.maps.joinToString { m -> "'$m'" }}") }
      out.appendLine("Sections for PopTracker: ${layout.sections.size}, ${layout.sections.count { it.visibility.isNotEmpty() }} with visibility rules")
      // The item grid, in counts only (no item's name or code)
      val items = pack.readItems(variant.key)
      out.appendLine(
        "Items read: ${items.itemsRead}; grid items ${items.items?.items?.size ?: 0}; cell codes resolved ${items.codesResolved}, " +
          "not ${items.codesUnresolved}; images wanted ${items.imagesWanted}, found ${items.imagesFound}; item notes ${items.notes.size}",
      )
      for ((name, tree) in listOf("compact" to items.items?.compact, "all" to items.items?.all)) {
        if (tree == null) {
          out.appendLine("  Tree $name: none")
          continue
        }
        val kinds = sortedMapOf<String, Int>()
        var blank = 0
        fun count(node: PackItemNode) {
          kinds.merge(node.kind.name, 1, Int::plus)
          blank += node.rows.sumOf { row -> row.count { it < 0 } }
          node.children.forEach(::count)
        }
        count(tree)
        out.appendLine("  Tree $name: ${packItemCellCount(tree)} item cells, $blank blank cells; nodes ${kinds.entries.joinToString { "${it.key} ${it.value}" }}")
      }
      // REAL_PACK_RUN: the copy PopTracker runs on, of the first variant, in that folder (to try with PopTracker itself)
      System.getenv("REAL_PACK_RUN")?.ifBlank { null }?.takeIf { variant == pack.variants.first() }?.let { run ->
        runCopy(pack.bytes, pack.root, variant.key, layout.sections, File(run).toPath())
        out.appendLine("Run copy: $run")
      }
      out.appendLine("Notes:")
      layout.notes.forEach { out.appendLine("  $it") }
    }
    File("build").mkdirs()
    File("build/real-pack-report.txt").writeText(out.toString())
    println(out)
  }
}
