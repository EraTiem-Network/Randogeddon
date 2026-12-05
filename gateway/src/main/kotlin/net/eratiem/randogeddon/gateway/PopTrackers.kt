package net.eratiem.randogeddon.gateway

import java.io.ByteArrayInputStream
import java.nio.file.Files
import java.nio.file.Path
import java.nio.file.StandardCopyOption
import java.security.SecureRandom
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

/** How long after a failed run the slot's next one starts at the earliest (a pack that can't run isn't started on and on). */
internal const val RETRY_MILLIS = 60_000L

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
 * The copy of a pack PopTracker runs on, in [dest] (made anew): every file of the zip [bytes] below its [root], the
 * pack's `scripts/init.lua` (its [variant]'s and the root's) renamed `scripts/rg_pack_init.lua` with ours in its place,
 * the [sections] and the codes of the [items] to report for ours ([itemsLua]), and the manifest without its
 * `versions_url` (PopTracker would ask the internet for updates). The zip was checked at its upload (its size, its
 * entries, no path out of it); an entry leading out is skipped even so.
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
    runCatching { PackJson.parseToJsonElement(Files.readString(manifest)) as? JsonObject }.getOrNull()?.let { fields ->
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
 * too ([left]), and its key is forgotten with it: a key works once, and only while its run lasts. A run that ends by
 * itself, doesn't connect and report within [START_MILLIS], or isn't let in by the game server, failed: its slot's next
 * one starts [RETRY_MILLIS] later at the earliest.
 */
class PopTrackers(
  private val config: PopTrackerConfig,
  private val homes: Path,
  private val clock: () -> Long = System::currentTimeMillis,
  private val entryUrl: (secret: String) -> String = { "ws://127.0.0.1:${config.port}/$POPTRACKER_PATH/$it" },
  private val start: (command: List<String>, home: Path) -> Process = ::startPopTracker,
) {
  private val logger = LoggerFactory.getLogger(PopTrackers::class.java)

  private class Run(
    val key: String, val launch: PopTrackerLaunch, val secret: String, val process: Process, val started: Long,
    @Volatile var state: PopTrackerState,
  ) {
    /** Its one connection came in. */
    val entered = AtomicBoolean()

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

    /** A viewer asked for it within [BUSY_MILLIS] of [now]: it isn't stopped for another slot's. */
    fun viewedLately(now: Long): Boolean = viewed?.let { now - it < BUSY_MILLIS } == true
  }

  private val runs = ConcurrentHashMap<String, Run>()
  private val bySecret = ConcurrentHashMap<String, Run>()

  /** The slots whose last run failed, until when no new one starts. */
  private val failed = ConcurrentHashMap<String, Long>()

  val enabled: Boolean get() = config.binary.isNotBlank()

  /** The command a slot's PopTracker runs with: its pack's copy, variant, and the entry with its run's [secret]. */
  internal fun command(launch: PopTrackerLaunch, secret: String): List<String> = listOf(config.binary) +
    (if (launch.variant.isNotEmpty()) listOf("--pack-variant", launch.variant) else emptyList()) +
    listOf("--ap-host", entryUrl(secret), "--ap-slot", launch.slot, launch.copy.toString())

  /**
   * [key]'s PopTracker as it is now: running (connected, and reported since: its state), starting, or why not; started
   * first where none runs, or anew where its [launch] changed, its last one failed [RETRY_MILLIS] ago or longer, and
   * there is room ([PopTrackerConfig.atOnce]).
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
    runs[key]?.let { run ->
      if (run.launch != launch) {
        stop(key)
        return@let
      }
      if (background) run.asked = now else run.viewed = now
      if (!run.process.isAlive) return fail(run, "it ended by itself (exit code ${runCatching { run.process.exitValue() }.getOrNull()})")
      if (run.reported) return PopTrackerView(PackLogicStatus.RUNNING, launch.pack, run.state)
      if (now - run.started > START_MILLIS) {
        return fail(run, if (run.connectedAt > 0) "no report since it connected" else "it didn't connect within ${START_MILLIS / 1000} s")
      }
      return PopTrackerView(PackLogicStatus.STARTING, launch.pack)
    }
    failed[key]?.let { until -> if (now < until) return PopTrackerView(PackLogicStatus.FAILED, launch.pack) else failed.remove(key) }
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
    val run = launch(key, launch, now)
    if (run == null) {
      failed[key] = now + RETRY_MILLIS
      return PopTrackerView(PackLogicStatus.FAILED, launch.pack)
    }
    if (background) run.asked = now else run.viewed = now
    return PopTrackerView(PackLogicStatus.STARTING, launch.pack)
  }

  /** [run] failed ([why], said once): ended, and its slot's next run waits [RETRY_MILLIS]. */
  private fun fail(run: Run, why: String): PopTrackerView {
    logger.warn("PopTracker for {} failed: {}; tried again in {} s at the earliest", run.key, why, RETRY_MILLIS / 1000)
    stop(run.key)
    failed[run.key] = clock() + RETRY_MILLIS
    return PopTrackerView(PackLogicStatus.FAILED, run.launch.pack)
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
      val secret = newSecret()
      val process = start(command(launch, secret), home)
      val run = Run(key, launch, secret, process, now, PopTrackerState(emptyMap(), emptyList(), 0))
      Thread.ofVirtual().name("poptracker-$key").start {
        runCatching {
          process.inputStream.bufferedReader().useLines { lines ->
            lines.forEach { line -> readPopTrackerLine(line, run.state, clock())?.let { run.state = it } }
          }
        }
      }
      runs[key] = run
      bySecret[secret] = run
      logger.info("PopTracker started for {} (pack {})", key, launch.pack)
      run
    }.onFailure { logger.warn("PopTracker didn't start for {}: {}", key, it.message) }.getOrNull()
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

  /** The connection of the run whose key [secret] is ended: so does the run (it is started anew at the next look). */
  @Synchronized
  fun left(secret: String) {
    bySecret[secret]?.takeIf { runs[it.key] === it }?.let { stop(it.key) }
  }

  /** Ends [key]'s PopTracker, if one runs; its key is forgotten. */
  @Synchronized
  fun stop(key: String) {
    runs.remove(key)?.let { run ->
      bySecret.remove(run.secret)
      run.process.destroy()
      logger.info("PopTracker stopped for {}", key)
    }
  }

  /** Ends session [session]'s PopTrackers (its game server ended, or sleeps). */
  @Synchronized
  fun stopSession(session: String) {
    runs.values.filter { it.launch.session == session }.forEach { stop(it.key) }
  }

  /**
   * Ends those not asked for (by a viewer or the background, the later of the two) for [PopTrackerConfig.idleMillis],
   * and forgets those that ended by themselves.
   */
  @Synchronized
  fun stopIdle() {
    val now = clock()
    runs.values.filter { !it.process.isAlive || now - it.seen > config.idleMillis }.forEach { stop(it.key) }
    failed.entries.removeIf { it.value < now }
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
