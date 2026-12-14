package net.eratiem.randogeddon.gateway

import java.io.ByteArrayInputStream
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.security.SecureRandom
import java.time.Duration
import java.util.Base64
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.util.zip.ZipInputStream
import kotlin.io.path.createDirectories
import kotlin.io.path.deleteRecursively
import kotlin.io.path.exists
import kotlin.io.path.moveTo
import kotlin.io.path.writeText
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.intOrNull
import net.eratiem.randogeddon.shared.PackItemState
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.PopTrackerSection
import org.slf4j.LoggerFactory

// The packs' own logic from PopTracker itself (Phase 24): a pinned, unchanged release of PopTracker
// (https://github.com/black-sliver/PopTracker, GPL-3.0-only) that the gateway's image fetches with its source, run as a
// program of its own, without a screen (SDL's dummy video driver), one process per slot looked at. It runs on a copy of
// the pack with our Lua file before the pack's own `init.lua` (`poptracker/randogeddon.lua`), connects as a tracker of
// the slot to the gateway's forwarding entry (PopTrackerEntry.kt: on to the slot's game server, the room's password
// added there, only a tracker's packets passed on), and prints each section's state, the states of the items the pack's
// item grids name, and the tabs the pack switches to on its output, which is read here. Nothing of PopTracker is linked to the gateway or kept in the repository.

/** The settings of PopTracker's runs (`gateway.popTracker` in application.yaml). */
class PopTrackerConfig(
  /** PopTracker's program (the image's `/opt/poptracker/poptracker`); empty: no pack's logic is run. */
  val binary: String,
  /**
   * How many run at once at most: a viewer's one more stops one no viewer looked at lately ([PopTrackers.view]); the
   * tracker's background questions take only what is free.
   */
  val atOnce: Int = 8,
  /** How long one runs after the last question for its slot (a viewer's or the tracker's background one). */
  val idleMillis: Long = 10 * 60_000L,
  /** Its frames per second: it draws on without a screen as well, and its Lua runs once a frame. */
  val fps: Int = 4,
  /** The forwarding entry's port on 127.0.0.1 ([popTrackerEntry]); 0: a free one, taken at the gateway's start. */
  val port: Int = 0,
)

/** How long a run may take from its start until it connected and reported since: then it counts as failed. */
internal const val START_MILLIS = 60_000L

/**
 * How long after a failed run the slot's next one starts at the earliest, after its first failure in a row (a pack that
 * can't run isn't started on and on); doubled after each further one, up to [RETRY_CAP_MILLIS] ([retryWait]).
 */
internal const val RETRY_MILLIS = 60_000L

/** The longest a slot's next run waits after failures in a row ([retryWait]). */
internal const val RETRY_CAP_MILLIS = 30 * 60_000L

/**
 * A run that connected, reported, and still reported this long after its start worked: when it ends (or at its own
 * failure at the latest), its slot's failures in a row before it are forgotten.
 */
internal const val WORKED_MILLIS = 10 * 60_000L

/**
 * A slot's failures in a row are forgotten after this long without a new one ([PopTrackers.stopIdle]): longer than the
 * longest wait and a run's [START_MILLIS] after it, so the run after the longest wait still counts on from them.
 */
internal const val FAILURES_KEPT_MILLIS = 2 * RETRY_CAP_MILLIS

/**
 * A run that reported but then wrote no state line for this long failed (it hangs: its last state would show as running
 * for ever). Our Lua writes one at least every half minute (`QUIET_FRAMES` in randogeddon.lua): four of its quiet times.
 */
internal const val STALE_MILLIS = 2 * 60_000L

/** How long a failed run's output is read on after it was ended, for its last lines in the log. */
private const val DRAIN_MILLIS = 300L

/** The wait before a slot's next run after its [failures]-th failure in a row: [RETRY_MILLIS] doubled, at most [RETRY_CAP_MILLIS]. */
internal fun retryWait(failures: Int): Long =
  (RETRY_MILLIS shl (failures - 1).coerceIn(0, 20)).coerceAtMost(RETRY_CAP_MILLIS)

/**
 * A run a viewer looked at within this long isn't stopped for another one at the cap ([PopTrackerConfig.atOnce]): the
 * web app asks every few seconds while a pack map is open, and two slots taking turns would each start anew all the time.
 */
internal const val BUSY_MILLIS = 30_000L

/**
 * While this many runs are still starting (not yet connected and reported), a background question starts no other: when
 * a player wakes the game server, the tracker asks for every slot with a pack within seconds, and they come one or two
 * at a time instead of all in the same second. A viewer's question starts its slot's at once.
 */
internal const val BACKGROUND_STARTS = 2

/** Tab switches at most this far apart are one burst (a pack switches nested tabs one after another). */
internal const val TAB_BURST_MILLIS = 1_000L

/** The most tab switches kept of one burst (the last ones). */
private const val MAX_TABS = 16

/** A section's state as PopTracker gives it: its `AccessibilityLevel`, its checks not done yet, whether it is shown. */
typealias PopSection = PopTrackerSection

/** PopTracker's `AccessibilityLevel`: what a section's [PopSection.level] means. */
object AccessibilityLevel {
  const val NONE = 0
  const val PARTIAL = 1
  const val INSPECT = 3
  const val SEQUENCE_BREAK = 5
  const val NORMAL = 6
  const val CLEARED = 7
}

/**
 * What a PopTracker reported last: its sections by code (`@Location/Section`) and when ([updated]; 0: not yet), the
 * pack's files it loaded, the tab titles of its last burst of switches ([tabs], in their order; [tabAt]: the last), and
 * the items its item grids name by code, those it found ([items]), and when it reported them ([itemsAt]; 0: not yet).
 */
data class PopTrackerState(
  val sections: Map<String, PopSection>,
  val files: List<String>,
  val updated: Long,
  val tabs: List<String> = emptyList(),
  val tabAt: Long = 0,
  val items: Map<String, PackItemState> = emptyMap(),
  val itemsAt: Long = 0,
)

/**
 * How a slot's PopTracker is started: for [session]'s slot [slot] (its name), on [pack]'s copy [copy] made by
 * [runCopy] (its [stamp]: which preparation of the pack it is of), in its [variant]. Another one for the same slot ends
 * the one that runs.
 */
data class PopTrackerLaunch(
  val session: String, val slot: String, val pack: String, val copy: Path, val variant: String, val stamp: String = "",
)

/** A slot's PopTracker as [PopTrackers.view] finds it: its status, and with [PackLogicStatus.RUNNING] its last report. */
data class PopTrackerView(val status: PackLogicStatus, val pack: String? = null, val state: PopTrackerState? = null)

/** A run's slot, for its one connection through the forwarding entry: its key, its session and its slot's name. */
data class PopTrackerSlot(val key: String, val session: String, val slot: String)

private val FILE_LOADED = Regex("""^Loading (maps|locations|items|layouts) from "(.+)"\.\.\.\s*$""")
private const val STATE_LINE = "RG-STATE "
private const val TAB_LINE = "RG-TAB "
private const val ITEMS_LINE = "RG-ITEMS "

/** The most lines of a run's own output kept for the log of its failure (its last ones). */
internal const val OUTPUT_LINES = 40

/** The most characters kept of one line of a run's output (a longer one is cut, `…` after it). */
internal const val OUTPUT_LINE_CHARS = 300

/**
 * [line] of a run's output as it is kept: its first [OUTPUT_LINE_CHARS] characters (`…` after a cut), the run's key
 * [secret] made `***` wherever it starts within them (PopTracker may print its command line, or the entry's address it
 * connects to, both with the key), control characters made `?` ([withoutControls], as [printable] makes them). Only the
 * kept part is looked at.
 */
internal fun keptLine(line: String, secret: String): String {
  val end = minOf(line.length, OUTPUT_LINE_CHARS)
  val kept = StringBuilder(end + 4)
  var at = 0
  while (at < end) {
    if (secret.isNotEmpty() && line[at] == secret[0] && line.startsWith(secret, at)) {
      kept.append("***")
      at += secret.length
    } else {
      kept.append(line[at])
      at++
    }
  }
  if (line.length > OUTPUT_LINE_CHARS) kept.append('…')
  return withoutControls(kept.toString(), '?')
}

/**
 * What one run wrote on its output, for the log when it fails: the last [OUTPUT_LINES] of its lines that aren't our
 * Lua's (`RG-STATE `, `RG-ITEMS `, `RG-TAB `), each as [keptLine] makes it (its key [secret] taken out before it is
 * kept), in a ring of that fixed size; and how many lines and characters it wrote in all, and how many of each of ours
 * (a run that floods its output shows by them). Our own lines are only counted. Written by the run's reading thread,
 * read when it fails.
 */
internal class PopTrackerOutput(private val secret: String) {
  private val ring = arrayOfNulls<String>(OUTPUT_LINES)
  private var next = 0
  private var lines = 0L
  private var chars = 0L
  private var states = 0L
  private var items = 0L
  private var tabs = 0L

  /** One line read of its output (without its line break). */
  @Synchronized
  fun add(line: String) {
    lines++
    chars += line.length + 1L
    when {
      line.startsWith(STATE_LINE) -> states++
      line.startsWith(ITEMS_LINE) -> items++
      line.startsWith(TAB_LINE) -> tabs++
      else -> {
        ring[next] = keptLine(line, secret)
        next = (next + 1) % OUTPUT_LINES
      }
    }
  }

  /**
   * The log's lines of it for the run [key] (`<session>/<slot>`): first what it wrote in all, then each kept line,
   * oldest first, as `PopTracker for <key> wrote: <line>`.
   */
  @Synchronized
  fun report(key: String): List<String> {
    val kept = (0 until OUTPUT_LINES).mapNotNull { ring[(next + it) % OUTPUT_LINES] }
    val others = lines - states - items - tabs
    val head = "PopTracker for $key wrote $lines lines ($chars characters): $states RG-STATE, $items RG-ITEMS, $tabs RG-TAB, " +
      "$others others" + if (kept.isEmpty()) "" else "; the last ${kept.size} of those others:"
    return listOf(head) + kept.map { "PopTracker for $key wrote: $it" }
  }
}

/**
 * The questions PopTracker's dialogs ask on its console where the system has no dialog program (tinyfiledialogs), as a
 * line of its output, trimmed: each waits for an answer on its standard input, which is closed, and so asks again at
 * once, without end (a pack update found: hundreds of thousands of lines a second, nothing else done).
 */
private val CONSOLE_QUESTIONS = setOf("y/n:", "[O]kay/[C]ancel:", "[Y]es/[N]o/[C]ancel:")

/** The longest line of a run's output looked at as a console question ([asksOnConsole]): the questions with room. */
private const val MAX_QUESTION_LINE = 40

/** Why a run that asked a question on its console failed ([asksOnConsole]). */
internal const val ASKED_ON_CONSOLE = "it asked a question on its console (nobody answers there)"

/**
 * Whether [line] of a run's output is one of PopTracker's console questions ([CONSOLE_QUESTIONS]), trimmed; a line that
 * only holds one among other text isn't. Read for every line: a longer line is no question by its length alone.
 */
internal fun asksOnConsole(line: String): Boolean = line.length <= MAX_QUESTION_LINE && line.trim() in CONSOLE_QUESTIONS

/** The most codes a run copy asks PopTracker about ([itemsLua]), and the most item states taken of its line. */
internal const val MAX_ITEM_CODES = 4_000

/** The longest item `Icon` kept (longer ones are cut). */
private const val MAX_ICON = 400

/** The longest item `Type`, badge text or badge text colour kept (longer ones are cut). */
private const val MAX_ITEM_TEXT = 60

/**
 * One item's entry of an `RG-ITEMS` line: `[Type, Active 1/0, CurrentStage, AcquiredCount, Icon, BadgeText,
 * BadgeTextColor]`; `null` where it isn't a list of seven of those kinds.
 */
private fun itemState(value: JsonElement): PackItemState? {
  val fields = (value as? JsonArray)?.takeIf { it.size == 7 }?.map { it as? JsonPrimitive ?: return null } ?: return null
  fun text(at: Int, max: Int) = fields[at].takeIf { it.isString }?.content?.take(max)
  fun number(at: Int) = fields[at].takeIf { !it.isString }?.intOrNull
  return PackItemState(
    icon = text(4, MAX_ICON) ?: return null,
    type = text(0, MAX_ITEM_TEXT) ?: return null,
    active = (number(1) ?: return null) != 0,
    stage = number(2) ?: return null,
    count = number(3) ?: return null,
    badge = text(5, MAX_ITEM_TEXT) ?: return null,
    badgeColor = text(6, MAX_ITEM_TEXT) ?: return null,
  )
}

/**
 * [state] with one line of PopTracker's output taken in (its sections' states, its items' states, a tab it switched to,
 * or a file it loaded) at [now]; `null`: nothing new. A tab within [TAB_BURST_MILLIS] of the last one joins its burst,
 * else starts one. Of the items' line, an entry that isn't as our Lua writes it is left out, and [MAX_ITEM_CODES] are
 * taken at most.
 */
internal fun readPopTrackerLine(line: String, state: PopTrackerState, now: Long): PopTrackerState? {
  FILE_LOADED.matchEntire(line)?.let { match ->
    val file = "${match.groupValues[1]}:${match.groupValues[2]}"
    return if (file in state.files) null else state.copy(files = state.files + file)
  }
  if (line.startsWith(ITEMS_LINE)) {
    val json = runCatching { PackJson.parseToJsonElement(line.removePrefix(ITEMS_LINE)) as? JsonObject }.getOrNull() ?: return null
    val items = json.entries.asSequence()
      .mapNotNull { (code, value) -> itemState(value)?.let { code to it } }
      .take(MAX_ITEM_CODES)
      .toMap()
    return state.copy(items = items, itemsAt = now)
  }
  if (line.startsWith(TAB_LINE)) {
    val title = runCatching { PackJson.parseToJsonElement(line.removePrefix(TAB_LINE)) as? JsonPrimitive }.getOrNull()
      ?.takeIf { it.isString }?.content ?: return null
    val burst = if (state.tabs.isNotEmpty() && now - state.tabAt <= TAB_BURST_MILLIS) (state.tabs + title).takeLast(MAX_TABS) else listOf(title)
    return state.copy(tabs = burst, tabAt = now)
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

/**
 * `scripts/rg_items.lua` of a run copy: `RG_ITEMS`, the codes of the items to report (randogeddon.lua), each once, empty
 * ones left out, [MAX_ITEM_CODES] at most.
 */
internal fun itemsLua(items: List<String>): String = buildString {
  append("-- Written by Randogeddon's gateway: the codes of the items the pack's item grids name (randogeddon.lua)\n")
  append("RG_ITEMS = {\n")
  for (code in items.filter { it.isNotEmpty() }.distinct().take(MAX_ITEM_CODES)) append("  ").append(luaString(code)).append(",\n")
  append("}\n")
}

private val OUR_LUA: String by lazy {
  requireNotNull(PopTrackerConfig::class.java.getResourceAsStream("/poptracker/randogeddon.lua")) { "poptracker/randogeddon.lua is missing" }
    .use { it.readBytes().toString(Charsets.UTF_8) }
}

/**
 * The revision of what [runCopy] writes, in the copy's folder's name ([TrackerPacks.runCopy]): a copy an earlier one
 * wrote is written anew once (and removed), without the packs being prepared again ([PACK_READER]).
 * 2: the manifest without its `versions_url` also where it starts with a byte order mark.
 */
internal const val RUN_COPY = 2

/**
 * The copy of a pack PopTracker runs on, in [dest] (made anew): every file of the zip [bytes] below its [root], the
 * pack's `scripts/init.lua` (its [variant]'s and the root's) renamed `scripts/rg_pack_init.lua` with ours in its place,
 * the [sections] and the codes of the [items] to report for ours ([itemsLua]), and the manifest without its
 * `versions_url` (PopTracker would ask the internet for updates, and where its host isn't one PopTracker trusts, ask on
 * its console first, without end), read as [readPack] reads it: a byte order mark before it taken away. The zip was
 * checked at its upload (its size, its entries, no path out of it); an entry leading out is skipped even so.
 */
internal fun runCopy(
  bytes: ByteArray, root: String, variant: String, sections: List<PackSection>, dest: Path, items: List<String> = emptyList(),
) {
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
    scripts.resolve("rg_items.lua").writeText(itemsLua(items))
  }
  val manifest = fresh.resolve("manifest.json")
  if (manifest.exists()) {
    // As the pack reader reads it: with a byte order mark before it, it wouldn't parse and would keep its versions_url
    val text = Files.readAllBytes(manifest).decodeToString().removePrefix("\uFEFF")
    runCatching { PackJson.parseToJsonElement(text) as? JsonObject }.getOrNull()?.let { fields ->
      manifest.writeText(JsonObject(fields - "versions_url").toString())
    }
  }
  @OptIn(kotlin.io.path.ExperimentalPathApi::class)
  dest.deleteRecursively()
  fresh.moveTo(dest)
}

private val random = SecureRandom()

/** A run's key in its entry's path: 32 random bytes, URL-safe. */
private fun newSecret(): String = ByteArray(32).also(random::nextBytes).let { Base64.getUrlEncoder().withoutPadding().encodeToString(it) }

/**
 * The PopTrackers running, one per slot (by a key of the caller's, `<session>/<slot>`): [view] starts one where none
 * runs and gives what it reported last; [stopIdle] ends those not asked for for [PopTrackerConfig.idleMillis],
 * [stopSession] a session's (its game server ended or sleeps). [start] starts the process (the tests give a stand-in);
 * its output is read on a thread of its own.
 *
 * Each run has a key of its own, made at its start: PopTracker connects with it in its entry's path ([entryUrl]), and
 * the entry lets in one connection with it ([enter]), for the run's slot alone. When that connection ends the run ends
 * too ([left]), and its key is forgotten with it: a key works once, and only while its run lasts.
 *
 * A run failed where it ended by itself (its process, or its connection while its game server runs on), didn't start,
 * didn't connect and report within [START_MILLIS], reported and then fell silent for [STALE_MILLIS], wasn't let in by
 * the game server, or asked a question on its console ([asksOnConsole]: ended by its reading thread as it reads the
 * question, and counted right there): the failure is logged as a warning with why, and with the run's last lines of
 * output ([PopTrackerOutput]). Its slot's failures in a row are counted, and its next run waits [retryWait] (longer
 * after each), for a viewer's question as well; a run that worked ([WORKED_MILLIS]) ends the count, and so does another launch for
 * the slot (another pack, variant or preparation of it starts at once). A run the gateway ends itself ([stop],
 * [stopSession], [stopIdle], [stopAll], another launch, room at the cap) or whose game server went away didn't fail, and
 * nothing of its output is logged.
 */
class PopTrackers(
  private val config: PopTrackerConfig,
  private val homes: Path,
  private val clock: () -> Long = System::currentTimeMillis,
  private val entryUrl: (secret: String) -> String = { "ws://127.0.0.1:${config.port}/$POPTRACKER_PATH/$it" },
  /** Where a failure's lines go (each one line of the log); the tests read them here. */
  private val warn: (String) -> Unit = { line -> LoggerFactory.getLogger(PopTrackers::class.java).warn(line) },
  private val start: (command: List<String>, home: Path) -> Process = ::startPopTracker,
) {
  private val logger = LoggerFactory.getLogger(PopTrackers::class.java)

  private class Run(
    val key: String, val launch: PopTrackerLaunch, val secret: String, val process: Process, val started: Long,
    @Volatile var state: PopTrackerState,
  ) {
    /** What it wrote besides our Lua's lines, and how much ([PopTrackerOutput]). */
    val output = PopTrackerOutput(secret)

    /** The thread reading its output. */
    @Volatile
    var reader: Thread? = null

    /** Its one connection came in. */
    val entered = AtomicBoolean()

    /** It asked a question on its console ([asksOnConsole]) and was ended for it: its failure, whatever ends it next. */
    @Volatile
    var askedOnConsole = false

    /** When MultiServer let it in (`Connected`); 0: not yet. */
    @Volatile
    var connectedAt = 0L

    /** When a viewer (the web app's map) last asked for it; `null`: none did since it started. */
    @Volatile
    var viewed: Long? = null

    /** When the tracker's background question last asked for it; `null`: it didn't since it started. */
    @Volatile
    var asked: Long? = null

    /** The later of the two: what its idle time counts from. */
    val seen: Long get() = maxOf(viewed ?: started, asked ?: started)

    /** It connected and reported since: not starting any more. */
    val reported: Boolean get() = connectedAt > 0 && state.updated >= connectedAt

    /** It connected, reported, and still reported [WORKED_MILLIS] after its start. */
    val worked: Boolean get() = reported && state.updated - started >= WORKED_MILLIS

    /** A viewer asked for it within [BUSY_MILLIS] of [now]: it isn't stopped for another slot's. */
    fun viewedLately(now: Long): Boolean = viewed?.let { now - it < BUSY_MILLIS } == true
  }

  /**
   * A slot's failures in a row, for its [launch]: [count] of them, the last at [last], its next run not before [until].
   */
  private class Failures(val launch: PopTrackerLaunch, val count: Int, val last: Long, val until: Long)

  private val runs = ConcurrentHashMap<String, Run>()
  private val bySecret = ConcurrentHashMap<String, Run>()

  /** The slots whose runs failed lately, by their keys. */
  private val failed = ConcurrentHashMap<String, Failures>()

  val enabled: Boolean get() = config.binary.isNotBlank()

  /** The command a slot's PopTracker runs with: its pack's copy, variant, and the entry with its run's [secret]. */
  internal fun command(launch: PopTrackerLaunch, secret: String): List<String> = listOf(config.binary) +
    (if (launch.variant.isNotEmpty()) listOf("--pack-variant", launch.variant) else emptyList()) +
    listOf("--ap-host", entryUrl(secret), "--ap-slot", launch.slot, launch.copy.toString())

  /**
   * [key]'s PopTracker as it is now: running (connected, and reported since: its state), starting, or why not; started
   * first where none runs, or anew where its [launch] changed, its slot's wait after its last failure is over
   * ([retryWait]; at once for another launch than the one that failed), and there is room ([PopTrackerConfig.atOnce]).
   * One that failed by now ([failure]) is ended and counted.
   *
   * [background]: the tracker's own regular question, nobody looking (it keeps the dashboard's available checks). It
   * never stops another run: at the cap it is [PackLogicStatus.BUSY], and while [BACKGROUND_STARTS] runs are still
   * starting it starts none either ([PackLogicStatus.STARTING]). A viewer's question (the web app's map) at the cap stops
   * a run no viewer asked for within [BUSY_MILLIS] (one only the background asked for first, else the one a viewer asked
   * for longest ago); where every run had a viewer that lately, it is [PackLogicStatus.BUSY].
   */
  @Synchronized
  fun view(key: String, launch: PopTrackerLaunch, background: Boolean = false): PopTrackerView {
    if (!enabled) return PopTrackerView(PackLogicStatus.NO_POPTRACKER)
    val now = clock()
    // Another pack, variant or preparation for the slot: the failures of the one before don't hold it back
    failed[key]?.takeIf { it.launch != launch }?.let { failed.remove(key) }
    runs[key]?.let { run ->
      if (run.launch != launch) {
        stop(key)
        return@let
      }
      if (background) run.asked = now else run.viewed = now
      failure(run, now)?.let { why -> return fail(run, why) }
      if (run.reported) return PopTrackerView(PackLogicStatus.RUNNING, launch.pack, run.state)
      return PopTrackerView(PackLogicStatus.STARTING, launch.pack)
    }
    failed[key]?.takeIf { now < it.until }?.let { return PopTrackerView(PackLogicStatus.FAILED, launch.pack) }
    val cap = config.atOnce.coerceAtLeast(1)
    if (background) {
      if (runs.size >= cap) return PopTrackerView(PackLogicStatus.BUSY, launch.pack)
      if (runs.values.count { !it.reported } >= BACKGROUND_STARTS) return PopTrackerView(PackLogicStatus.STARTING, launch.pack)
    }
    while (runs.size >= cap) {
      // Those only the background asked for first, then the one a viewer asked for longest ago
      val idlest = runs.values.filter { !it.viewedLately(now) }.minWithOrNull(compareBy({ it.viewed ?: Long.MIN_VALUE }, { it.seen }))
        ?: return PopTrackerView(PackLogicStatus.BUSY, launch.pack)
      stop(idlest.key)
    }
    val run = runCatching { launch(key, launch, now) }.getOrElse {
      counted(key, launch, "it didn't start: ${it.message ?: it::class.simpleName}", null)
      return PopTrackerView(PackLogicStatus.FAILED, launch.pack)
    }
    if (background) run.asked = now else run.viewed = now
    return PopTrackerView(PackLogicStatus.STARTING, launch.pack)
  }

  /**
   * Why [run] failed by [now]: it asked a question on its console, ended by itself, didn't connect and report within
   * [START_MILLIS] of its start, or reported and then wrote no state line for [STALE_MILLIS]; `null`: it didn't (yet).
   */
  private fun failure(run: Run, now: Long): String? = when {
    run.askedOnConsole -> ASKED_ON_CONSOLE
    !run.process.isAlive -> "it ended by itself (exit code ${runCatching { run.process.exitValue() }.getOrNull()})"
    run.reported -> (now - run.state.updated).takeIf { it > STALE_MILLIS }?.let { "no report for ${it / 1000} s" }
    now - run.started > START_MILLIS ->
      if (run.connectedAt > 0) "no report since it connected" else "it didn't connect within ${START_MILLIS / 1000} s"
    else -> null
  }

  /**
   * [run] failed ([why]; [ASKED_ON_CONSOLE] where it asked a question on its console, whatever found it ended first):
   * ended (its last output read on for a moment), and counted with its last lines ([counted]).
   */
  private fun fail(run: Run, why: String): PopTrackerView {
    end(run.key)
    // Its last lines (a crash says why at its end): its output is read until it closes, or for a moment at most; not
    // where its reading thread is the one failing it (it read all of them)
    run.reader?.takeIf { it !== Thread.currentThread() }?.let { runCatching { it.join(Duration.ofMillis(DRAIN_MILLIS)) } }
    counted(run.key, run.launch, if (run.askedOnConsole) ASKED_ON_CONSOLE else why.replace(run.secret, "***"), run.output)
    return PopTrackerView(PackLogicStatus.FAILED, run.launch.pack)
  }

  /**
   * [run] asked a question on its console and was ended for it by its reading thread: it failed, counted at once (no
   * look has to find it), where it is still its slot's run (nothing where the gateway ended it already).
   */
  @Synchronized
  private fun failAsked(run: Run) {
    if (runs[run.key] === run) fail(run, ASKED_ON_CONSOLE)
  }

  /**
   * One more failure in a row of [key]'s slot for [launch] (the first where the failures before were another launch's):
   * its next run waits [retryWait]. Logged as warnings: the failure with [why], the wait and its place in the row, then
   * what the run wrote ([output]'s report; `null`: it didn't start).
   */
  private fun counted(key: String, launch: PopTrackerLaunch, why: String, output: PopTrackerOutput?) {
    val now = clock()
    val count = (failed[key]?.takeIf { it.launch == launch }?.count ?: 0) + 1
    val wait = retryWait(count)
    failed[key] = Failures(launch, count, now, now + wait)
    warn("PopTracker for $key failed (failure $count in a row): $why; tried again in ${wait / 1000} s at the earliest")
    output?.report(key)?.forEach(warn)
  }

  /** [key]'s run started for [launch] at [now]; it throws where it can't be started. */
  private fun launch(key: String, launch: PopTrackerLaunch, now: Long): Run {
    val home = homes.resolve(key.replace(Regex("[^A-Za-z0-9_.-]"), "_"))
    @OptIn(kotlin.io.path.ExperimentalPathApi::class)
    home.deleteRecursively()
    // No question about update checks at its first start, a low frame rate, and no autosave of an earlier run
    val settings = home.resolve(".config/PopTracker").createDirectories()
    settings.resolve("PopTracker.json").writeText(
      """{"format_version": 1, "check_for_updates": false, "fps_limit": ${config.fps}, "software_fps_limit": ${config.fps}}""",
    )
    processUser?.let { user -> generateSequence(settings) { it.parent }.takeWhile { it.startsWith(home) }.forEach { user.share(it) } }
    val secret = newSecret()
    val process = start(command(launch, secret), home)
    val run = Run(key, launch, secret, process, now, PopTrackerState(emptyMap(), emptyList(), 0))
    run.reader = Thread.ofVirtual().name("poptracker-$key").start {
      runCatching {
        process.inputStream.bufferedReader().useLines { lines ->
          for (line in lines) {
            run.output.add(line)
            if (asksOnConsole(line)) {
              // Nobody answers: it would ask again at once, without end. Ended right here, forcibly (SDL may take a
              // plain end as a quit event, which a waiting question never reads), its output read no further
              run.askedOnConsole = true
              process.endTree()
              break
            }
            readPopTrackerLine(line, run.state, clock())?.let { run.state = it }
          }
        }
      }
      if (run.askedOnConsole) failAsked(run)
    }
    runs[key] = run
    bySecret[secret] = run
    logger.info("PopTracker started for {} (pack {})", key, launch.pack)
    return run
  }

  /**
   * The run whose key [secret] is, for its one connection (the forwarding entry's): its slot; `null` where no run has
   * that key (any more), or its connection came in already.
   */
  fun enter(secret: String): PopTrackerSlot? {
    val run = bySecret[secret] ?: return null
    if (!run.process.isAlive || !run.entered.compareAndSet(false, true)) return null
    return PopTrackerSlot(run.key, run.launch.session, run.launch.slot)
  }

  /** The connection of the run whose key [secret] is was let in by the game server (`Connected`). */
  fun connected(secret: String) {
    bySecret[secret]?.let { it.connectedAt = clock() }
  }

  /** The game server refused the connection of the run whose key [secret] is ([why]): it failed. */
  @Synchronized
  fun refused(secret: String, why: String) {
    bySecret[secret]?.takeIf { runs[it.key] === it }?.let { fail(it, "the game server refused it: $why") }
  }

  /**
   * The connection of the run whose key [secret] is ended: so does the run. [failure]: why it failed (it ended by
   * itself: PopTracker's side, or the game server's while that runs on); `null`: not the run's doing (its game server
   * went away, or didn't run), it is started anew at the next look; but one that asked a question on its console failed
   * for that. Nothing where the run was ended already (by the gateway: its connection ends after that).
   */
  @Synchronized
  fun left(secret: String, failure: String?) {
    val run = bySecret[secret]?.takeIf { runs[it.key] === it } ?: return
    if (failure == null && !run.askedOnConsole) stop(run.key) else fail(run, failure ?: ASKED_ON_CONSOLE)
  }

  /** Ends [key]'s PopTracker, if one runs (not a failure); its key is forgotten. */
  @Synchronized
  fun stop(key: String) {
    end(key)
  }

  /**
   * [key]'s run ended and forgotten with its key (first, so its connection's end finds it gone), if one runs; one that
   * worked ends its slot's failures in a row.
   */
  private fun end(key: String): Run? = runs.remove(key)?.also { run ->
    bySecret.remove(run.secret)
    run.process.destroy()
    logger.info("PopTracker stopped for {}", key)
    if (run.worked) failed.remove(key)
  }

  /**
   * Ends session [session]'s PopTrackers (its game server ended, or sleeps): not their failure. Their slots' failures in
   * a row stay (a pack that fails fails again once the game server is woken).
   */
  @Synchronized
  fun stopSession(session: String) {
    runs.values.filter { it.launch.session == session }.forEach { stop(it.key) }
  }

  /**
   * Ends those not asked for (by a viewer or the background, the later of the two) for [PopTrackerConfig.idleMillis];
   * of the others, those that failed by now ([failure]: ended by themselves, starting too long, silent too long) fail.
   * Forgets the failures in a row of slots without a new one for [FAILURES_KEPT_MILLIS].
   */
  @Synchronized
  fun stopIdle() {
    val now = clock()
    for (run in runs.values.toList()) {
      if (now - run.seen > config.idleMillis) stop(run.key) else failure(run, now)?.let { fail(run, it) }
    }
    failed.entries.removeIf { now - it.value.last > FAILURES_KEPT_MILLIS }
  }

  /** Ends all of them (the gateway's stop). */
  @Synchronized
  fun stopAll() = runs.keys.toList().forEach(::stop)

  /** How many run now. */
  val running: Int get() = runs.values.count { it.process.isAlive }
}

/** A path that is nothing: where PopTracker is told its certificates are ([popTrackerEnvironment]). */
internal const val NO_CERTIFICATES = "/nonexistent"

/**
 * What PopTracker's environment gets besides [startProcess]'s: its own [home], SDL without a screen or sound, and no
 * certificates (`SSL_CERT_FILE`, `SSL_CERT_DIR` naming [NO_CERTIFICATES]). Without its own bundle (removed in the image)
 * it would take the system's, read its community pack list and each pack's updates at every start (not to be turned
 * off), and where it finds one ask on its console, without end ([asksOnConsole]); with none, no HTTPS request gets
 * through and it runs on. It needs none: its one connection is the forwarding entry's, `ws://127.0.0.1`.
 */
internal fun popTrackerEnvironment(home: Path): Map<String, String> = mapOf(
  "HOME" to home.toString(), "SDL_VIDEODRIVER" to "dummy", "SDL_AUDIODRIVER" to "dummy",
  "SSL_CERT_FILE" to NO_CERTIFICATES, "SSL_CERT_DIR" to NO_CERTIFICATES,
)

/**
 * PopTracker as Archipelago's processes run ([startProcess]: their user, no secret in its environment; the variables it
 * adds pass that filter), with [popTrackerEnvironment].
 */
private fun startPopTracker(command: List<String>, home: Path): Process = startProcess(
  command, home = Path.of(command.first()).parent, extra = popTrackerEnvironment(home), oomScore = OOM_FIRST,
)
