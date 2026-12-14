package net.eratiem.randogeddon.server.config

import java.nio.file.Path
import kotlin.io.path.extension
import kotlin.io.path.listDirectoryEntries
import kotlin.io.path.name
import kotlin.io.path.readLines
import kotlin.io.path.readText
import kotlin.io.path.walk
import kotlin.test.Test
import kotlin.test.assertTrue

/**
 * In the native image Ktor finds the serializer of what a route answers or receives by reflection, which works only
 * for the types in `META-INF/native-image/.../reachability-metadata.json`: one missing there passes every JVM test and
 * answers a bare 500 on the server (the game icons' section did, 0.24.6). So every `@Serializable` type of `shared`
 * named on a line that answers or receives (`respond(`, `respond<`, `receive<`) must be listed; one only inside another
 * named on that line (a field of it) needn't. An answer by a function's result names its type: `respond<T>(...)`.
 */
class NativeImageMetadataTest {
  @Test
  fun everyTypeAnsweredOrReceivedIsListed() {
    val missing = unlisted(
      Path.of("src/main/kotlin"),
      Path.of("src/main/resources/META-INF/native-image/net.eratiem.randogeddon/server/reachability-metadata.json"),
    )
    assertTrue(missing.isEmpty(), "Not in the server's reachability-metadata.json (each type with its Companion): $missing")
  }
}

private val SHARED = Path.of("../shared/src/commonMain/kotlin/net/eratiem/randogeddon/shared")
private val SERIALIZABLE = Regex("""@Serializable(?:\([^)]*\))?\s+(?:@\w+(?:\([^)]*\))?\s+)*(?:data\s+|value\s+)?class\s+(\w+)""")
private val LISTED = Regex(""""type":\s*"net\.eratiem\.randogeddon\.shared\.(\w+)"""")
private val ANSWERS = Regex("""\b(respond|receive|receiveNullable)\s*[(<]""")
private val NAME = Regex("""\b[A-Z]\w*\b""")

/** The types named where [sources] answer or receive that [metadata] lacks, each with its first place. */
internal fun unlisted(sources: Path, metadata: Path): Map<String, String> {
  val fields = mutableMapOf<String, Set<String>>()
  SHARED.listDirectoryEntries("*.kt").forEach { file ->
    val text = file.readText()
    SERIALIZABLE.findAll(text).forEach { match ->
      val open = text.indexOf('(', match.range.last)
      fields[match.groupValues[1]] = if (open < 0 || text.substring(match.range.last + 1, open).isNotBlank()) emptySet()
      else NAME.findAll(text.substring(open, closing(text, open))).map { it.value }.toSet()
    }
  }
  val listed = LISTED.findAll(metadata.readText()).map { it.groupValues[1] }.toSet()
  val missing = sortedMapOf<String, String>()
  sources.walk().filter { it.extension == "kt" }.forEach { file ->
    file.readLines().forEachIndexed { i, line ->
      if (!ANSWERS.containsMatchIn(line)) return@forEachIndexed
      val named = NAME.findAll(line).map { it.value }.filter { it in fields }.toSet()
      val inner = named.flatMap { fields.getValue(it) - it }.toSet()
      (named - inner - listed).forEach { missing.putIfAbsent(it, "${file.name}:${i + 1}") }
    }
  }
  return missing
}

/** Where the parenthesis opened at [open] in [text] closes. */
private fun closing(text: String, open: Int): Int {
  var depth = 0
  for (i in open until text.length) {
    when (text[i]) {
      '(' -> depth++
      ')' -> if (--depth == 0) return i
    }
  }
  return text.length
}
