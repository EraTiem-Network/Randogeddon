package net.eratiem.randogeddon.gateway

import java.io.ByteArrayInputStream
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.util.concurrent.ConcurrentHashMap
import java.util.zip.ZipInputStream
import kotlin.io.path.createDirectories
import kotlin.io.path.deleteRecursively
import kotlin.io.path.exists
import kotlin.io.path.moveTo
import kotlin.io.path.writeText
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import org.slf4j.LoggerFactory

// The packs' own logic from PopTracker itself (Phase 24): a pinned, unchanged release of PopTracker
// (https://github.com/black-sliver/PopTracker, GPL-3.0-only) that the gateway's image fetches with its source, run as a
// program of its own, without a screen (SDL's dummy video driver), one process per slot looked at. It runs on a copy of
// the pack with our Lua file before the pack's own `init.lua` (`poptracker/randogeddon.lua`), connects to the slot's
// game server by its command line as a tracker, and prints each section's state on its output, which is read here.
// Nothing of PopTracker is linked to the gateway or kept in the repository.

/** The settings of PopTracker's runs (`gateway.popTracker` in application.yaml). */
class PopTrackerConfig(
  /** PopTracker's program (the image's `/opt/poptracker/poptracker`); empty: no pack's logic is run. */
  val binary: String,
  /** How many run at once at most: one more stops the one looked at least recently. */
  val atOnce: Int = 8,
  /** How long one runs after the last look at its slot. */
  val idleMillis: Long = 10 * 60_000L,
  /** Its frames per second: it draws on without a screen as well, and its Lua runs once a frame. */
  val fps: Int = 4,
)

/** A section's state as PopTracker gives it: its `AccessibilityLevel`, its checks not done yet, whether it is shown. */
data class PopSection(val level: Int, val available: Int, val visible: Boolean)

/** PopTracker's `AccessibilityLevel`: what a section's [PopSection.level] means. */
object AccessibilityLevel {
  const val NONE = 0
  const val PARTIAL = 1
  const val INSPECT = 3
  const val SEQUENCE_BREAK = 5
  const val NORMAL = 6
  const val CLEARED = 7
}

/** What a PopTracker reported last: its sections by code (`@Location/Section`) and the pack's files it loaded. */
data class PopTrackerState(val sections: Map<String, PopSection>, val files: List<String>, val updated: Long)

/** How a slot's PopTracker is started: the pack's copy to run ([runCopy]), its variant, the game server and the slot. */
data class PopTrackerLaunch(val pack: Path, val variant: String, val host: String, val slot: String)

private val FILE_LOADED = Regex("""^Loading (maps|locations|items|layouts) from "(.+)"\.\.\.\s*$""")
private const val STATE_LINE = "RG-STATE "

/** [state] with one line of PopTracker's output taken in (its sections' states, or a file it loaded); `null`: nothing new. */
internal fun readPopTrackerLine(line: String, state: PopTrackerState, now: Long): PopTrackerState? {
  FILE_LOADED.matchEntire(line)?.let { match ->
    val file = "${match.groupValues[1]}:${match.groupValues[2]}"
    return if (file in state.files) null else state.copy(files = state.files + file)
  }
  if (!line.startsWith(STATE_LINE)) return null
  val json = runCatching { PackJson.parseToJsonElement(line.removePrefix(STATE_LINE)) as? JsonObject }.getOrNull() ?: return null
  val sections = json.mapNotNull { (code, value) ->
    val numbers = (value as? JsonArray)?.map { (it as? JsonPrimitive)?.intOrNull } ?: return@mapNotNull null
    if (numbers.size < 3 || numbers.any { it == null }) return@mapNotNull null
    code to PopSection(numbers[0]!!, numbers[1]!!, numbers[2] != 0)
  }.toMap()
  return state.copy(sections = sections, updated = now)
}

/** [text] as a Lua string literal. */
private fun luaString(text: String): String = buildString {
  append('"')
  for (c in text) {
    when {
      c == '"' || c == '\\' -> append('\\').append(c)
      c < ' ' -> append("\\").append(c.code.toString().padStart(3, '0'))
      else -> append(c)
    }
  }
  append('"')
}

/** `scripts/rg_sections.lua` of a run copy: `RG_SECTIONS`, each section's code and its visibility's rule sets. */
internal fun sectionsLua(sections: List<PackSection>): String = buildString {
  append("-- Written by Randogeddon's gateway: the pack's sections and their visibility rules (randogeddon.lua)\n")
  append("RG_SECTIONS = {\n")
  for (section in sections) {
    append("  {").append(luaString(section.code)).append(", {")
    append(section.visibility.joinToString(", ") { set -> set.joinToString(", ", "{", "}") { rule -> rule.joinToString(", ", "{", "}", transform = ::luaString) } })
    append("}},\n")
  }
  append("}\n")
}

private val OUR_LUA: String by lazy {
  requireNotNull(PopTrackerConfig::class.java.getResourceAsStream("/poptracker/randogeddon.lua")) { "poptracker/randogeddon.lua is missing" }
    .use { it.readBytes().toString(Charsets.UTF_8) }
}

/**
 * The copy of a pack PopTracker runs on, in [dest] (made anew): every file of the zip [bytes] below its [root], the
 * pack's `scripts/init.lua` (its [variant]'s and the root's) renamed `scripts/rg_pack_init.lua` with ours in its place,
 * the [sections] for ours, and the manifest without its `versions_url` (PopTracker would ask the internet for updates).
 * The zip was checked at its upload (its size, its entries, no path out of it); an entry leading out is skipped even so.
 */
internal fun runCopy(bytes: ByteArray, root: String, variant: String, sections: List<PackSection>, dest: Path) {
  val fresh = dest.resolveSibling("${dest.fileName}.new")
  @OptIn(kotlin.io.path.ExperimentalPathApi::class)
  fresh.deleteRecursively()
  fresh.createDirectories()
  val prefix = root.trimEnd('/').let { if (it.isEmpty()) "" else "$it/" }
  ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
    while (true) {
      val entry = zip.nextEntry ?: break
      val name = entry.name.replace('\\', '/')
      if (entry.isDirectory || !name.startsWith(prefix)) continue
      val path = name.removePrefix(prefix)
      if (path.isEmpty() || packPath(path) != path) continue
      val target = fresh.resolve(path).normalize()
      if (!target.startsWith(fresh)) continue
      target.parent.createDirectories()
      Files.copy(zip, target, StandardCopyOption.REPLACE_EXISTING)
    }
  }
  for (folder in listOfNotNull(variant.takeIf { it.isNotEmpty() }, "")) {
    val scripts = if (folder.isEmpty()) fresh.resolve("scripts") else fresh.resolve(folder).resolve("scripts")
    val init = scripts.resolve("init.lua")
    if (!init.exists()) continue
    init.moveTo(scripts.resolve("rg_pack_init.lua"), overwrite = true)
    init.writeText(OUR_LUA)
    scripts.resolve("rg_sections.lua").writeText(sectionsLua(sections))
  }
  val manifest = fresh.resolve("manifest.json")
  if (manifest.exists()) {
    runCatching { PackJson.parseToJsonElement(Files.readString(manifest)) as? JsonObject }.getOrNull()?.let { fields ->
      manifest.writeText(JsonObject(fields - "versions_url").toString())
    }
  }
  @OptIn(kotlin.io.path.ExperimentalPathApi::class)
  dest.deleteRecursively()
  fresh.moveTo(dest)
}

/**
 * The PopTrackers running, one per slot (by a key of the caller's, e.g. `<session>/<slot>`): [view] starts one where
 * none runs and gives what it reported last; [stopIdle] ends those not looked at for [PopTrackerConfig.idleMillis].
 * [start] starts the process (the tests give a stand-in); its output is read on a thread of its own.
 */
class PopTrackers(
  private val config: PopTrackerConfig,
  private val homes: Path,
  private val clock: () -> Long = System::currentTimeMillis,
  private val start: (command: List<String>, home: Path) -> Process = ::startPopTracker,
) {
  private val logger = LoggerFactory.getLogger(PopTrackers::class.java)

  private class Run(val launch: PopTrackerLaunch, val process: Process, @Volatile var state: PopTrackerState, @Volatile var seen: Long)

  private val runs = ConcurrentHashMap<String, Run>()

  val enabled: Boolean get() = config.binary.isNotBlank()

  /** The command a slot's PopTracker runs with: its pack, variant and the game server as a tracker (no password). */
  internal fun command(launch: PopTrackerLaunch): List<String> = listOf(config.binary) +
    (if (launch.variant.isNotEmpty()) listOf("--pack-variant", launch.variant) else emptyList()) +
    listOf("--ap-host", launch.host, "--ap-slot", launch.slot, launch.pack.toString())

  /**
   * What [key]'s PopTracker reported last (`null` before its first report, or without PopTracker); started first where
   * none runs, or anew where it ended or its [launch] changed.
   */
  @Synchronized
  fun view(key: String, launch: PopTrackerLaunch): PopTrackerState? {
    if (!enabled) return null
    val now = clock()
    val run = runs[key]?.takeIf { it.process.isAlive && it.launch == launch } ?: run {
      runs.remove(key)?.process?.destroy()
      while (runs.size >= config.atOnce.coerceAtLeast(1)) {
        val oldest = runs.entries.minByOrNull { it.value.seen } ?: break
        stop(oldest.key)
      }
      launch(key, launch, now) ?: return null
    }
    run.seen = now
    return run.state.takeIf { it.updated > 0 }
  }

  private fun launch(key: String, launch: PopTrackerLaunch, now: Long): Run? {
    val home = homes.resolve(key.replace(Regex("[^A-Za-z0-9_.-]"), "_"))
    return runCatching {
      @OptIn(kotlin.io.path.ExperimentalPathApi::class)
      home.deleteRecursively()
      // No question about update checks at its first start, a low frame rate, and no autosave of an earlier run
      val settings = home.resolve(".config/PopTracker").createDirectories()
      settings.resolve("PopTracker.json").writeText(
        """{"format_version": 1, "check_for_updates": false, "fps_limit": ${config.fps}, "software_fps_limit": ${config.fps}}""",
      )
      processUser?.let { user -> generateSequence(settings) { it.parent }.takeWhile { it.startsWith(home) }.forEach { user.share(it) } }
      val process = start(command(launch), home)
      val run = Run(launch, process, PopTrackerState(emptyMap(), emptyList(), 0), now)
      Thread.ofVirtual().name("poptracker-$key").start {
        runCatching {
          process.inputStream.bufferedReader().useLines { lines ->
            lines.forEach { line -> readPopTrackerLine(line, run.state, clock())?.let { run.state = it } }
          }
        }
      }
      runs[key] = run
      logger.info("PopTracker started for {}", key)
      run
    }.onFailure { logger.warn("PopTracker didn't start for {}: {}", key, it.message) }.getOrNull()
  }

  /** Ends [key]'s PopTracker, if one runs. */
  @Synchronized
  fun stop(key: String) {
    runs.remove(key)?.process?.let { process ->
      process.destroy()
      logger.info("PopTracker stopped for {}", key)
    }
  }

  /** Ends those not looked at for [PopTrackerConfig.idleMillis], and forgets those that ended by themselves. */
  @Synchronized
  fun stopIdle() {
    val now = clock()
    runs.entries.filter { !it.value.process.isAlive || now - it.value.seen > config.idleMillis }.forEach { stop(it.key) }
  }

  /** Ends all of them (the gateway's stop). */
  @Synchronized
  fun stopAll() = runs.keys.toList().forEach(::stop)

  /** How many run now. */
  val running: Int get() = runs.values.count { it.process.isAlive }
}

/**
 * PopTracker as Archipelago's processes run ([startProcess]: their user, no secret in its environment), with its own
 * [home] and SDL without a screen or sound.
 */
private fun startPopTracker(command: List<String>, home: Path): Process = startProcess(
  command, home = Path.of(command.first()).parent,
  extra = mapOf("HOME" to home.toString(), "SDL_VIDEODRIVER" to "dummy", "SDL_AUDIODRIVER" to "dummy"),
  oomScore = OOM_FIRST,
)
