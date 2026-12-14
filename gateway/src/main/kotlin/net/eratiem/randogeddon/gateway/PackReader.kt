package net.eratiem.randogeddon.gateway

import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.util.zip.ZipInputStream
import kotlin.math.roundToInt
import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.longOrNull
import net.eratiem.randogeddon.shared.PackPlace
import net.eratiem.randogeddon.shared.PackTab

// A PopTracker pack read as data, by its documented format (PopTracker's doc/PACKS.md): its manifest, its maps, its
// locations with where they are on the maps, and its layouts' tabs. Nothing of it runs: its Lua is only searched for the
// calls that name its maps, locations and layouts files, for its table of Archipelago location IDs and for the numbers
// it assigns to names. No code of PopTracker is used.

/** A tracker pack that can't be taken, or a change to one that can't be made: what to tell the Administrator. */
class TrackerPackProblem(message: String) : Exception(message)

/** The largest pack taken (the panel's picker and the tracker's limit are the same). */
internal const val MAX_PACK_BYTES = 64L * 1024 * 1024

/** The most files a pack may hold, and unpack to: more is no tracker pack, but a zip made to keep a core busy. */
private const val MAX_PACK_ENTRIES = 5_000
private const val MAX_PACK_UNPACKED = 512L * 1024 * 1024

/** The largest JSON or Lua file read, and how much of them is read in all. */
private const val MAX_TEXT_FILE = 8L * 1024 * 1024
private const val MAX_TEXTS = 64L * 1024 * 1024

/** The largest map image read, and the most pixels one may have (more is listed without its image). */
internal const val MAX_PACK_IMAGE = 32L * 1024 * 1024
internal const val MAX_MAP_PIXELS = 25_000_000L

/**
 * A square's edge and its border where a map gives none (PopTracker's documentation names no defaults: these are
 * ours, small enough to sit on any map).
 */
private const val DEFAULT_LOCATION_SIZE = 16
private const val DEFAULT_BORDER = 1

/** How deep a pack's locations nest at most (deeper ones are left out), and how far a section's `ref` is followed. */
private const val MAX_DEPTH = 32
private const val MAX_REFS = 8

/** How many notes a pack keeps at most (the rest are counted in a last one). */
private const val MAX_NOTES = 40

/**
 * The version of what this reader takes of a pack, kept in each prepared pack (`PreparedPack.reader`): raised at every
 * change of what it reads or how (a pack prepared by an older reader is prepared again by itself, [TrackerPacks]).
 * 1: `.jsonc` files read as JSON, numbers written as strings taken, a place's map found in other case.
 * 2: the ID table also as `Locations.MAPPING`.
 * 3: the ID table's keys also as a name the Lua assigns a number (`[BASE + 1]`), locations without a name taken (as
 * PopTracker takes them), and the tabs of the pack's layouts with the maps each one shows.
 * 4: each matched location's section code (`PreparedPack.checkSections`), for the pack's own logic from PopTracker: a
 * prepared file without them would show no level of the pack's on its map.
 * 5: the pack's items and item layouts, its item images on sheets (`PreparedPack.items`, [readItems]).
 */
internal const val PACK_READER = 5

/**
 * PopTracker's JSON: comments (`//`, `/* */`) and trailing commas are common in packs, as are keys a reader doesn't know.
 * A file that doesn't parse even so is left out and named in the notes.
 */
@OptIn(ExperimentalSerializationApi::class)
internal val PackJson = Json {
  allowComments = true
  allowTrailingComma = true
  isLenient = true
  ignoreUnknownKeys = true
}

/** A variant of a pack (its manifest's `variants`): its key, which is also its folder, its name and flags. */
internal data class PackVariant(val key: String, val name: String, val flags: List<String>)

/** What a pack's `manifest.json` says of it. */
internal data class PackManifest(
  val name: String,
  val gameName: String?,
  val uid: String?,
  val version: String?,
  val variants: List<PackVariant>,
)

/**
 * A pack's zip, read once ([readPack]): its manifest, its JSON (`.json`, `.jsonc`) and Lua files' texts and every
 * file's path, both below its root (where the manifest is: the zip's top, or the one folder everything is in), and
 * what wasn't read.
 */
internal class PackContents(
  val bytes: ByteArray,
  val root: String,
  val manifest: PackManifest,
  val texts: Map<String, String>,
  val files: Set<String>,
  val notes: List<String>,
) {
  /** The variants to choose from: the manifest's, or the root alone where it names none. */
  val variants: List<PackVariant> = manifest.variants.ifEmpty { listOf(PackVariant("", manifest.name, emptyList())) }

  private val parsed = mutableMapOf<String, JsonElement?>()
  private val unparsed = linkedMapOf<String, String>()

  /** The JSON file [path], parsed once; `null` (and a note) where it doesn't parse. */
  fun json(path: String): JsonElement? = parsed.getOrPut(path) {
    val text = texts[path] ?: return@getOrPut null
    runCatching { PackJson.parseToJsonElement(text) }
      .onFailure { unparsed[path] = it.message?.lineSequence()?.firstOrNull()?.take(160).orEmpty() }
      .getOrNull()
  }

  /** The files [json] couldn't parse, with why. */
  fun unparsed(): Map<String, String> = unparsed

  /** Whether [path] is in another variant's folder than [variant] (the root's files are every variant's). */
  fun elsewhere(path: String, variant: String): Boolean =
    manifest.variants.any { it.key != variant && path.startsWith("${it.key}/") }

  /**
   * The file a pack names as [path] for [variant]: in the variant's folder first, then at the root (PopTracker looks
   * in both); by the exact path, else one that differs only in case. `null`: none.
   */
  fun find(path: String, variant: String): String? {
    val clean = packPath(path) ?: return null
    val tried = listOfNotNull("$variant/$clean".takeIf { variant.isNotEmpty() }, clean)
    tried.firstOrNull { it in files }?.let { return it }
    return tried.firstNotNullOfOrNull { want -> files.firstOrNull { it.equals(want, ignoreCase = true) } }
  }

  /**
   * The bytes of [paths] (below the root), each at most [max] (`null` for one larger): read from the zip once more,
   * only these.
   */
  fun read(paths: Set<String>, max: Long): Map<String, ByteArray?> {
    val found = mutableMapOf<String, ByteArray?>()
    val buffer = ByteArray(64 * 1024)
    ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
      while (found.size < paths.size) {
        val entry = zip.nextEntry ?: break
        val name = entry.name.replace('\\', '/').takeIf { it.startsWith(root) }?.removePrefix(root) ?: continue
        if (entry.isDirectory || name !in paths || name in found) continue
        val out = ByteArrayOutputStream()
        while (true) {
          val n = zip.read(buffer)
          if (n < 0) break
          out.write(buffer, 0, n)
          if (out.size() > max) break
        }
        found[name] = out.toByteArray().takeIf { it.size <= max }
      }
    }
    return found
  }
}

private val DRIVE = Regex("^[A-Za-z]:")

/** An entry's name that leads out of where it is unpacked: absolute, `..`, a drive. */
private fun leadsOut(name: String): Boolean = name.startsWith("/") || name.split('/').any { it == ".." } || DRIVE.containsMatchIn(name)

/** A JSON file of a pack: `.json`, or `.jsonc` (JSON with comments, as many packs name theirs: the same to this reader). */
internal fun isJson(name: String): Boolean = name.endsWith(".json", ignoreCase = true) || name.endsWith(".jsonc", ignoreCase = true)

internal fun isLua(name: String): Boolean = name.endsWith(".lua", ignoreCase = true)

private fun isText(name: String): Boolean = isJson(name) || isLua(name)

/**
 * Reads an uploaded pack once, entry by entry: a zip of at most [MAX_PACK_ENTRIES] files that unpack to at most
 * [MAX_PACK_UNPACKED], none of them leading out of it, with a `manifest.json` that names the pack (at its top, or in
 * its one folder: that folder is then its root). Its JSON (`.json`, `.jsonc`) and Lua files are kept (each up to
 * [MAX_TEXT_FILE], up to [MAX_TEXTS] in all: a larger one is noted and left out); of the rest only the paths.
 */
internal fun readPack(bytes: ByteArray): PackContents {
  if (bytes.size > MAX_PACK_BYTES) throw TrackerPackProblem("it is larger than ${MAX_PACK_BYTES / 1024 / 1024} MB")
  var entries = 0
  var unpacked = 0L
  var textBytes = 0L
  val names = linkedSetOf<String>()
  val texts = linkedMapOf<String, String>()
  val notes = mutableListOf<String>()
  val buffer = ByteArray(64 * 1024)
  try {
    ZipInputStream(ByteArrayInputStream(bytes)).use { zip ->
      while (true) {
        val entry = zip.nextEntry ?: break
        if (++entries > MAX_PACK_ENTRIES) throw TrackerPackProblem("it holds more than $MAX_PACK_ENTRIES files")
        val name = entry.name.replace('\\', '/')
        if (leadsOut(name)) throw TrackerPackProblem("an entry leads out of the pack ($name)")
        val kept = ByteArrayOutputStream().takeIf { !entry.isDirectory && isText(name) }
        var size = 0L
        // Every entry is counted as it unpacks; of a text no more is kept than one may have
        while (true) {
          val n = zip.read(buffer)
          if (n < 0) break
          unpacked += n
          size += n
          if (unpacked > MAX_PACK_UNPACKED) {
            throw TrackerPackProblem("it unpacks to more than ${MAX_PACK_UNPACKED / 1024 / 1024} MB")
          }
          if (kept != null && size <= MAX_TEXT_FILE) kept.write(buffer, 0, n)
        }
        if (entry.isDirectory) continue
        names += name
        if (kept == null) continue
        when {
          size > MAX_TEXT_FILE -> notes += "$name: larger than ${MAX_TEXT_FILE / 1024 / 1024} MB, not read"
          textBytes + size > MAX_TEXTS -> notes += "$name: not read (the pack's JSON and Lua files are over ${MAX_TEXTS / 1024 / 1024} MB together)"
          else -> {
            textBytes += size
            texts[name] = kept.toByteArray().decodeToString().removePrefix("﻿")
          }
        }
      }
    }
  } catch (e: TrackerPackProblem) {
    throw e
  } catch (e: Exception) {
    throw TrackerPackProblem("it is no valid zip (${e.message})")
  }
  if (entries == 0) throw TrackerPackProblem("it is no valid zip")
  val manifestEntry = names.filter { it.substringAfterLast('/') == "manifest.json" && it.count { c -> c == '/' } <= 1 }
    .minByOrNull { it.length }
    ?: throw TrackerPackProblem("it has no manifest.json (at its top or in its one folder): no PopTracker pack")
  val root = manifestEntry.removeSuffix("manifest.json")
  val manifestText = texts[manifestEntry] ?: throw TrackerPackProblem("its manifest.json can't be read")
  val manifest = runCatching { PackJson.parseToJsonElement(manifestText) }.getOrNull()?.let(::manifestOf)
    ?: throw TrackerPackProblem("its manifest.json names no pack (it needs a name)")
  return PackContents(
    bytes, root, manifest,
    texts.filterKeys { it.startsWith(root) }.mapKeys { it.key.removePrefix(root) },
    names.filter { it.startsWith(root) }.mapTo(linkedSetOf()) { it.removePrefix(root) },
    notes,
  )
}

/** A manifest's facts; `null` without a name. Values that aren't short text are left out. */
private fun manifestOf(element: JsonElement): PackManifest? {
  val fields = element as? JsonObject ?: return null
  val name = fields.text("name") ?: return null
  val variants = (fields["variants"] as? JsonObject)?.entries?.mapNotNull { (key, value) ->
    // Its key is a folder of the pack
    if (key.isBlank() || packPath(key) != key || '/' in key) return@mapNotNull null
    val about = value as? JsonObject
    PackVariant(key, about?.text("display_name") ?: key, about?.get("flags").texts())
  }.orEmpty()
  return PackManifest(name, fields.text("game_name"), fields.text("package_uid"), fields.text("package_version"), variants)
}

/** A path as a pack names it, below its root: `\` as `/`, no `./` or leading `/`; `null` for one that leads out. */
internal fun packPath(given: String): String? {
  val parts = given.trim().replace('\\', '/').split('/').filter { it.isNotEmpty() && it != "." }
  if (parts.isEmpty() || parts.any { it == ".." } || DRIVE.containsMatchIn(parts.first())) return null
  return parts.joinToString("/")
}

private fun JsonObject.text(key: String): String? =
  (this[key] as? JsonPrimitive)?.takeIf { it.isString }?.content?.trim()?.take(200)?.ifEmpty { null }

/** [text] and [number] for the pack's other readers (PackItemsReader.kt); other files have a `text` of their own. */
internal fun JsonObject.packText(key: String): String? = text(key)

internal fun JsonObject.packNumber(key: String): Double? = number(key)

/** A number, or a string that is one (`"x": "120"`: packs write either). */
private fun JsonObject.number(key: String): Double? = (this[key] as? JsonPrimitive)?.let { value ->
  if (value.isString) value.content.trim().toDoubleOrNull()?.takeIf { it.isFinite() } else value.doubleOrNull
}

private fun JsonElement?.texts(): List<String> =
  (this as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content?.take(80) }.orEmpty()

// ---------------------------------------------------------------------------------------------------- the Lua parts

/** A call with one string literal (either quote) and nothing more: `"maps/" .. name` is no file this reader can tell. */
private val ADD_MAPS = Regex("""Tracker\s*:\s*AddMaps\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)""")
private val ADD_LOCATIONS = Regex("""Tracker\s*:\s*AddLocations\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)""")
private val ADD_LAYOUTS = Regex("""Tracker\s*:\s*AddLayouts\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)""")
private val ADD_ITEMS = Regex("""Tracker\s*:\s*AddItems\s*\(\s*(?:"([^"\n]*)"|'([^'\n]*)')\s*\)""")
private val LUA_BLOCK = Regex("""\[(=*)\[""")
/** The ID table's start: `LOCATION_MAPPING = {` as most packs name it, or `Locations.MAPPING = {` (Ship of Harkinian's). */
private val MAPPING_START = Regex("""(?:\bLOCATION_MAPPING|\bLocations\s*\.\s*MAPPING)\s*=\s*\{""")
/** A Lua number as the ID table's keys and the names' numbers are written: decimal, or hex with `0x`. */
private const val LUA_INTEGER = """0[xX][0-9A-Fa-f]+|\d+"""
private const val LUA_NAME = """[A-Za-z_]\w*"""
/** An ID table's key: `[7001]`, `[NAME + 1]`, `[NAME - 1]`, `[1 + NAME]` or `[NAME]`. */
private val MAPPING_KEY = Regex(
  """\[\s*(?:($LUA_INTEGER)|($LUA_NAME)\s*([+-])\s*($LUA_INTEGER)|($LUA_INTEGER)\s*\+\s*($LUA_NAME)|($LUA_NAME))\s*]\s*=\s*""",
)
/** A name assigned at the start of a line (`local` before it or not), with what is assigned (to the line's end). */
private val LUA_ASSIGNMENT = Regex("""(?m)^[ \t]*(?:local[ \t]+)?($LUA_NAME)[ \t]*=(?!=)[ \t]*(.*?)[ \t;]*$""")
private val LUA_NUMBER = Regex("^(?:$LUA_INTEGER)$")
internal val LUA_STRING = Regex(""""((?:[^"\\\n]|\\.)*)"|'((?:[^'\\\n]|\\.)*)'""")

/**
 * [lua] without its comments (`-- …` to the line's end, `--[[ … ]]` and `--[==[ … ]==]`), its strings kept: a call
 * or a table entry commented out isn't taken.
 */
internal fun withoutLuaComments(lua: String): String {
  val out = StringBuilder(lua.length)
  var i = 0
  var quote: Char? = null
  while (i < lua.length) {
    val c = lua[i]
    if (quote != null) {
      out.append(c)
      if (c == '\\' && i + 1 < lua.length) {
        out.append(lua[i + 1])
        i += 2
        continue
      }
      if (c == quote || c == '\n') quote = null
      i++
      continue
    }
    if (c == '"' || c == '\'') {
      quote = c
      out.append(c)
      i++
      continue
    }
    if (c == '-' && lua.startsWith("--", i)) {
      val block = LUA_BLOCK.matchAt(lua, i + 2)
      i = if (block != null) {
        val close = "]${block.groupValues[1]}]"
        val end = lua.indexOf(close, block.range.last + 1)
        if (end < 0) lua.length else end + close.length
      } else {
        lua.indexOf('\n', i).let { if (it < 0) lua.length else it }
      }
      continue
    }
    out.append(c)
    i++
  }
  return out.toString()
}

/**
 * The files a pack's Lua names in `Tracker:AddMaps("…")` (or, with [locations], `Tracker:AddLocations("…")`), with
 * a string literal (either quote); in the order of its Lua files (by path) and of the calls in each.
 */
internal fun declaredFiles(luas: Map<String, String>, locations: Boolean): List<String> =
  declaredFiles(luas, if (locations) ADD_LOCATIONS else ADD_MAPS)

private fun declaredFiles(luas: Map<String, String>, call: Regex): List<String> =
  luas.entries.sortedBy { it.key }.flatMap { (_, lua) -> call.findAll(withoutLuaComments(lua)).map { it.groupValues[1].ifEmpty { it.groupValues[2] } }.toList() }

/**
 * The names a pack's Lua assigns a number to (`BASE_ID = 7000`, `local BASE_ID = 0x1B58`, at the start of a line), for
 * an ID table's keys ([idTable]): [numbers] those assigned one number (as often as it may be), [unclear] the others
 * (assigned different numbers, or anything but a number), with why. A name the Lua never assigns is in neither.
 */
internal data class LuaConstants(val numbers: Map<String, Long> = emptyMap(), val unclear: Map<String, String> = emptyMap()) {
  /** Why [name] has no number. */
  fun why(name: String): String = unclear[name] ?: "never assigned a number"
}

/** What [luas] (their texts, comments aside) assign to names, read as [LuaConstants]. */
internal fun luaConstants(luas: Iterable<String>): LuaConstants {
  val numbers = mutableMapOf<String, MutableSet<Long>>()
  val other = mutableSetOf<String>()
  for (lua in luas) for (match in LUA_ASSIGNMENT.findAll(withoutLuaComments(lua))) {
    val name = match.groupValues[1]
    val value = match.groupValues[2]
    // `name = 1,` is a table's field, not a name of the Lua's own
    if (value.endsWith(",")) continue
    val number = value.takeIf { LUA_NUMBER.matches(it) }?.let(::luaInteger)
    if (number == null) other += name else numbers.getOrPut(name) { linkedSetOf() } += number
  }
  val unclear = linkedMapOf<String, String>()
  other.forEach { unclear[it] = "assigned other than a number" }
  numbers.filterValues { it.size > 1 }.keys.filter { it !in unclear }.forEach { unclear[it] = "assigned ${numbers.getValue(it).size} different numbers" }
  return LuaConstants(numbers.filter { it.key !in unclear }.mapValues { it.value.single() }, unclear)
}

private fun luaInteger(text: String): Long? = if (text.startsWith("0x", ignoreCase = true)) text.drop(2).toLongOrNull(16) else text.toLongOrNull()

/**
 * A pack's table of Archipelago location IDs (`LOCATION_MAPPING = { [7001] = {"@Area/Location/Section"}, … }`): per ID
 * the `@` strings of its entry, at any depth of its braces (several where it names several sections; its other strings
 * aren't taken). A key is a number, or a name [constants] knows the number of, plus or minus a number
 * (`[BASE + 1]`); a line of the table that isn't such an entry, or names no section, is counted in [skipped], and the
 * names its keys use that have no number are in [unresolved] (with why).
 */
internal data class IdTable(val entries: List<Pair<Long, List<String>>>, val skipped: Int, val unresolved: Map<String, String> = emptyMap())

internal fun idTable(lua: String, constants: LuaConstants = LuaConstants()): IdTable? {
  val code = withoutLuaComments(lua)
  val start = MAPPING_START.find(code) ?: return null
  val open = start.range.last
  val close = closingBrace(code, open) ?: code.length
  val body = code.substring(open + 1, close)
  val entries = mutableListOf<Pair<Long, List<String>>>()
  var skipped = 0
  val unresolved = linkedMapOf<String, String>()
  /** [name]'s number; `null` (and [unresolved] told) where it has none. */
  fun number(name: String): Long? = constants.numbers[name] ?: null.also { unresolved.getOrPut(name) { constants.why(name) } }
  // Where the entries taken are: a line with an `=` outside all of them is one this reader doesn't take
  val covered = mutableListOf<IntRange>()
  var at = 0
  while (true) {
    val key = MAPPING_KEY.find(body, at) ?: break
    val from = key.range.last + 1
    // The value: a table (of strings, or of tables of strings), over as many lines as it takes; or one string
    val end = when {
      from < body.length && body[from] == '{' -> closingBrace(body, from) ?: (body.length - 1)
      else -> LUA_STRING.matchAt(body, from)?.range?.last ?: key.range.last
    }
    val value = body.substring(from, end + 1)
    val g = key.groupValues
    val id = when {
      g[1].isNotEmpty() -> luaInteger(g[1])
      g[2].isNotEmpty() -> number(g[2])?.let { base -> luaInteger(g[4])?.let { if (g[3] == "+") base + it else base - it } }
      g[6].isNotEmpty() -> number(g[6])?.let { base -> luaInteger(g[5])?.let { base + it } }
      else -> number(g[7])
    }
    val strings = LUA_STRING.findAll(value).map { it.groupValues[1].ifEmpty { it.groupValues[2] } }.filter { it.startsWith("@") }.toList()
    if (id == null || strings.isEmpty()) skipped++ else entries += id to strings
    covered += key.range.first..end
    at = end + 1
  }
  var offset = 0
  for (line in body.split('\n')) {
    val range = offset until offset + line.length
    offset += line.length + 1
    if ('=' in line && covered.none { it.first <= range.last && range.first <= it.last }) skipped++
  }
  return IdTable(entries, skipped, unresolved)
}

/**
 * The ID tables of [variant]'s Lua files (its folder's and the root's, by path), their keys' names resolved with what
 * all of those files assign ([luaConstants]).
 */
internal fun PackContents.idTables(variant: String): List<IdTable> {
  val luas = texts.filter { (path, _) -> isLua(path) && !elsewhere(path, variant) }.toSortedMap().values
  if (luas.none { MAPPING_START.containsMatchIn(it) }) return emptyList()
  val constants = luaConstants(luas)
  return luas.mapNotNull { idTable(it, constants) }
}

/** The index of the `}` that closes the `{` at [open] in Lua [code] (braces in strings don't count); `null`: none. */
private fun closingBrace(code: String, open: Int): Int? {
  var depth = 0
  var quote: Char? = null
  var i = open
  while (i < code.length) {
    val c = code[i]
    if (quote != null) {
      if (c == '\\') i++ else if (c == quote || c == '\n') quote = null
    } else when (c) {
      '"', '\'' -> quote = c
      '{' -> depth++
      '}' -> if (--depth == 0) return i
    }
    i++
  }
  return null
}

// ------------------------------------------------------------------------------------------- maps and locations

/** A map of the pack's maps file: its name, its image's path, its squares' default edge and border. */
internal data class PackMapDef(val name: String, val image: String, val size: Int, val border: Int)

/** Where a location is on a map: `x`, `y` (its square's centre), its own edge if it gives one. */
private class Spot(val map: String, val x: Double, val y: Double, val size: Int?)

/** A location of the pack: its name, the one above it (in the file, or its `parent`), its places and its sections. */
private class Loc(
  val name: String, var parent: Loc?, val parentKey: String?, val spots: List<Spot>, val visibility: List<List<String>> = emptyList(),
) {
  val sections = mutableListOf<Sec>()
  var id = name
}

/** A section: its name, a `ref` to another section (it stands for that one then), its checks; the Archipelago names it stands for. */
private class Sec(val loc: Loc, val name: String?, val ref: String?, val checks: Int, val visibility: List<List<String>> = emptyList()) {
  val links = linkedSetOf<String>()
}

/**
 * A pack's maps and places for a variant, matched with a game's locations: each map with its image's path in the pack
 * and its places (only those with a check), and the counts; [notes]: what wasn't taken.
 */
internal class PackLayout(
  val maps: List<LaidMap>,
  /** The game's locations; `null`: no game to match with. */
  val locations: Int?,
  val placed: Int,
  val unmatched: Int,
  val notes: List<String>,
  /** How many of the pack's locations and sections were read (of the variant's locations files). */
  val locationsRead: Int = 0,
  val sectionsRead: Int = 0,
  /**
   * The ID table's entries (all of them, the game's IDs or not), their `@` strings, and how many entries name only
   * sections found (each string one section).
   */
  val idEntries: Int = 0,
  val idStrings: Int = 0,
  val idResolved: Int = 0,
  /** The ID table's `@` strings that name no section alone, each once, with why (in the table's order). */
  val idUnresolved: List<String> = emptyList(),
  /** The names the ID table's keys use that have no number ([LuaConstants]), each once, with why. */
  val idNames: List<String> = emptyList(),
  /** The tabs of the variant's layouts that show some of its maps ([tabsOf]). */
  val tabs: List<PackTab> = emptyList(),
  /** Every section of the variant's locations (no `ref`), for PopTracker's run ([PopTrackers]). */
  val sections: List<PackSection> = emptyList(),
  /**
   * Each Archipelago location (name) matched, with the code of the section it was matched to first ([PackSection.code]):
   * the ID table's first, in the table's order, else the one found by name.
   */
  val checkSections: Map<String, String> = emptyMap(),
)

/**
 * A section as PopTracker names it (`@` and its location's path, `/`, its name: [code]) with the visibility rules of its
 * location, of the locations above it and its own ([visibility]: each a rule set that must hold, see [rulesOf]).
 */
internal data class PackSection(val code: String, val visibility: List<List<List<String>>>)

/**
 * A pack's rules (`access_rules`, `visibility_rules`): any one of them holds (an empty list: always), each a list of
 * codes that must all hold. PopTracker takes a rule as a string of codes separated by commas or as a list of them.
 */
internal fun rulesOf(element: JsonElement?): List<List<String>> = (element as? JsonArray).orEmpty().mapNotNull { rule ->
  when (rule) {
    is JsonPrimitive -> rule.content.split(',')
    is JsonArray -> rule.mapNotNull { (it as? JsonPrimitive)?.content }
    else -> null
  }?.map { it.trim() }?.filter { it.isNotEmpty() }
}

internal class LaidMap(val name: String, val image: String?, val size: Int, val border: Int, val places: List<PackPlace>)

/**
 * The JSON files (`.json`, `.jsonc`) [variant] sees, by their path below the root: its folder's over the root's of
 * the same path.
 */
private fun PackContents.visibleJson(variant: String): List<String> {
  val root = texts.keys.filter { isJson(it) && !elsewhere(it, variant) }
  val own = if (variant.isEmpty()) emptyList() else root.filter { it.startsWith("$variant/") }
  val overridden = own.map { it.removePrefix("$variant/") }.toSet()
  return (own + root.filter { !it.startsWith("$variant/") || variant.isEmpty() }.filter { it !in overridden })
    .filter { it != "manifest.json" }.sorted()
}

/** The kinds of JSON files a pack's Lua names, each by its call (`Tracker:AddMaps("…")`). */
internal enum class PackFileKind(val call: Regex, private val label: String) {
  MAPS(ADD_MAPS, "maps file"),
  LOCATIONS(ADD_LOCATIONS, "locations file"),
  LAYOUTS(ADD_LAYOUTS, "layouts file"),
  ITEMS(ADD_ITEMS, "items file");

  override fun toString() = label
}

/**
 * The files of one kind [variant] has: the ones its Lua names (where they are there), else the JSON files that look
 * like it ([looksLike]); notes for named ones that aren't there, or weren't read (no JSON file, or one too large: its
 * own note says so), and for the files taken by their content instead.
 */
internal fun PackContents.filesOf(variant: String, kind: PackFileKind, notes: MutableList<String>, looksLike: (JsonElement) -> Boolean): List<String> {
  val luas = texts.filterKeys { isLua(it) && !elsewhere(it, variant) }
  val named = declaredFiles(luas, kind.call).distinct()
  val found = named.mapNotNull { path ->
    val file = find(path, variant)
    when {
      file == null -> notes += "Its Lua names the $kind $path, which isn't in the pack"
      file !in texts && !isJson(file) -> notes += "Its Lua names the $kind $path, which isn't a .json or .jsonc file: not read"
    }
    file?.takeIf { it in texts }
  }.distinct()
  if (found.isNotEmpty()) return found
  val looking = visibleJson(variant).filter { path -> json(path)?.let(looksLike) == true }
  if (named.isNotEmpty() && looking.isNotEmpty()) notes += "None of the ${kind}s its Lua names was read: taken by their content instead, ${looking.take(5).joinToString(", ")}"
  return looking
}

/** A maps file: a list of objects, each with a name and an image, none of them an item (`type`, `codes`). */
private fun looksLikeMaps(element: JsonElement): Boolean = element is JsonArray && element.isNotEmpty() && element.all {
  it is JsonObject && it.text("name") != null && it.text("img") != null && "type" !in it && "codes" !in it
}

/** A locations file: a list of objects, one at least with a name and children, sections or places on maps. */
private fun looksLikeLocations(element: JsonElement): Boolean = element is JsonArray && element.isNotEmpty() &&
  element.all { it is JsonObject } && element.any {
    it is JsonObject && it.text("name") != null && ("children" in it || "sections" in it || "map_locations" in it)
  }

/** The maps of [variant], in the order of its maps files and of each one's list (a second map of a name is left out). */
internal fun PackContents.mapsOf(variant: String, notes: MutableList<String> = mutableListOf()): List<PackMapDef> {
  val maps = linkedMapOf<String, PackMapDef>()
  for (file in filesOf(variant, PackFileKind.MAPS, notes, ::looksLikeMaps)) {
    val list = json(file) as? JsonArray ?: continue
    for (entry in list) {
      val map = entry as? JsonObject ?: continue
      val name = map.text("name") ?: continue
      val image = map.text("img") ?: continue
      val size = map.number("location_size")?.roundToInt()?.takeIf { it > 0 } ?: DEFAULT_LOCATION_SIZE
      val border = map.number("location_border_thickness")?.roundToInt()?.takeIf { it >= 0 } ?: DEFAULT_BORDER
      maps.putIfAbsent(name, PackMapDef(name, image, size, border))
    }
  }
  return maps.values.toList()
}

/**
 * [variant]'s maps and places, matched with [table] (the game's locations, name to ID; `null`: no game). A location's
 * ID is the path of names from the top of its file (its `parent`, where it names one, instead of the one above it in
 * the file), joined with `/`. Its sections are linked to Archipelago's locations: by the pack's ID table first
 * ([idTable]: `@Area/Location/Section` names the section `Section` of the location whose ID is `Area/Location`, else
 * of the only one whose ID ends with it), then, for the sections it didn't reach, by name: the section's own, the location's (where it is
 * the location's only section, or its only unnamed one), then `Location - Section`, `Location: Section`,
 * `Location Section`. A section with `ref` stands for the section it names. A place on a map shows its location's
 * sections (not its children's: they have places of their own), on the map its `map` names (exactly, else the one
 * map of that name in other case).
 *
 * A place's `x` and `y` (numbers, or strings of one) are its square's centre, in the map image's pixels: PopTracker's map widget
 * (`src/ui/mapwidget.cpp`) draws a location's square from `x - size / 2`, `y - size / 2`, with its border outside it
 * (`size + 2 * border` across in all); its documentation (doc/PACKS.md) doesn't say.
 */
internal fun PackContents.layout(variant: String, table: Map<String, Long>?): PackLayout {
  val notes = this.notes.toMutableList()
  val maps = mapsOf(variant, notes)
  val locs = mutableListOf<Loc>()
  fun read(element: JsonElement, parent: Loc?, depth: Int) {
    val fields = element as? JsonObject ?: return
    if (depth > MAX_DEPTH) return
    // A location without a name is one all the same (PopTracker shows it, its ID ending with `/`): packs leave the
    // name out of places that only show sections of other locations (`ref`)
    val name = fields.text("name").orEmpty()
    val spots = (fields["map_locations"] as? JsonArray).orEmpty().mapNotNull { spot ->
      val at = spot as? JsonObject ?: return@mapNotNull null
      val map = at.text("map") ?: return@mapNotNull null
      Spot(map, at.number("x") ?: return@mapNotNull null, at.number("y") ?: return@mapNotNull null, at.number("size")?.roundToInt()?.takeIf { it > 0 })
    }
    val loc = Loc(name, parent, fields.text("parent"), spots, rulesOf(fields["visibility_rules"]))
    locs += loc
    (fields["sections"] as? JsonArray).orEmpty().forEach { s ->
      val section = s as? JsonObject ?: return@forEach
      val hosted = "hosted_item" in section
      val count = section.number("item_count")?.roundToInt() ?: if (hosted) 0 else 1
      loc.sections += Sec(loc, section.text("name"), section.text("ref"), count, rulesOf(section["visibility_rules"]))
    }
    (fields["children"] as? JsonArray).orEmpty().forEach { read(it, loc, depth + 1) }
  }
  for (file in filesOf(variant, PackFileKind.LOCATIONS, notes, ::looksLikeLocations)) {
    (json(file) as? JsonArray)?.forEach { read(it, null, 0) }
  }

  // IDs by the file's tree, then each `parent` taken where it names one location (not one below it)
  fun ids() = locs.forEach { loc ->
    val names = ArrayDeque<String>()
    var at: Loc? = loc
    var steps = 0
    while (at != null && steps++ <= MAX_DEPTH) {
      names.addFirst(at.name)
      at = at.parent
    }
    loc.id = names.joinToString("/")
  }
  ids()
  var byName = locs.groupBy { it.name }
  /** The locations [path] names: the one of that ID (as PopTracker looks first), else those whose ID ends with it. */
  fun located(path: String): List<Loc> {
    val clean = path.removePrefix("@").trim('/')
    val found = byName[clean.substringAfterLast('/')].orEmpty().filter { it.id == clean || it.id.endsWith("/$clean") }
    return found.filter { it.id == clean }.ifEmpty { found }
  }
  var unparented = 0
  locs.filter { it.parentKey != null }.forEach { loc ->
    val target = located(loc.parentKey!!).singleOrNull()
    var above = target
    while (above != null && above !== loc) above = above.parent
    if (target == null || above === loc) unparented++ else loc.parent = target
  }
  if (unparented > 0) notes += "$unparented locations' parent wasn't found (or is one of their own): they stay where their file has them"
  ids()
  byName = locs.groupBy { it.name }

  /**
   * The section that [path] (`Area/Location/Section`, `@` before it or not) names: the only location of that path,
   * its (first) section of that name; else `null`, and [why] is told why.
   */
  fun section(path: String, why: (String) -> Unit = {}): Sec? {
    val clean = path.removePrefix("@").trim()
    if ('/' !in clean) return null.also { why("it names no location and section") }
    val found = located(clean.substringBeforeLast('/'))
    val loc = found.singleOrNull() ?: return null.also { why(if (found.isEmpty()) "no such location" else "${found.size} locations of that path") }
    return loc.sections.firstOrNull { it.name == clean.substringAfterLast('/') } ?: null.also { why("its location has no such section") }
  }

  // The pack's ID table: each of its `@` strings looked up, the game's IDs or not
  val tables = idTables(variant)
  val idEntries = tables.flatMap { it.entries }
  val idNames = linkedMapOf<String, String>().apply { tables.forEach { putAll(it.unresolved) } }
  val targets = mutableMapOf<String, Sec?>()
  val idUnresolved = linkedMapOf<String, String>()
  for (string in idEntries.flatMap { it.second }) {
    if (string in targets) continue
    var why = ""
    targets[string] = section(string) { why = it }?.let { if (it.ref == null) it else null.also { why = "it names a section with ref" } }
    if (targets[string] == null) idUnresolved[string] = why
  }

  val checks = locs.flatMap { it.sections }.filter { it.ref == null && it.checks > 0 }
  // Each Archipelago location's first section (a `ref` section is never linked itself: it stands for the one it names)
  val firstSection = linkedMapOf<String, Sec>()
  if (table != null) {
    val names = table.keys
    val byId = table.entries.associate { (name, id) -> id to name }
    // (a) the pack's ID table
    var unknownIds = 0
    var notFound = 0
    val missed = linkedSetOf<String>()
    var skipped = tables.sumOf { it.skipped }
    for ((id, strings) in idEntries) {
      val name = byId[id]
      if (name == null) {
        unknownIds++
        continue
      }
      for (string in strings) {
        val target = targets[string]
        if (target == null) {
          notFound++
          missed += string
        } else {
          target.links += name
          firstSection.putIfAbsent(name, target)
        }
      }
    }
    if (tables.isNotEmpty()) {
      notes += "Its ID table: ${idEntries.size} entries; $unknownIds IDs not of the game, $notFound sections not found or not " +
        "one alone, $skipped lines skipped" +
        (if (idNames.isEmpty()) "" else " (keys by a name without a number: " + idNames.entries.take(5).joinToString("; ") { (name, why) -> "$name, $why" } + ")")
      if (missed.isNotEmpty()) {
        notes += "Not found or not one alone, for example: " + missed.take(3).joinToString("; ") { "$it (${idUnresolved[it]})" }
      }
    }
    // (b) by name, for the sections the table didn't reach
    for (sec in checks.filter { it.links.isEmpty() }) {
      val loc = sec.loc
      val name = sec.name
      val only = loc.sections.size == 1 || (name == null && loc.sections.count { it.name == null } == 1)
      val found = when {
        name != null && name in names -> name
        only && loc.name in names -> loc.name
        name != null -> listOf("${loc.name} - $name", "${loc.name}: $name", "${loc.name} $name").firstOrNull { it in names }
        else -> null
      }
      found?.let {
        sec.links += it
        firstSection.putIfAbsent(it, sec)
      }
    }
  }

  /** What [sec] stands for: its own links, or those of the section its `ref` names (and so on, a few steps). */
  fun linksOf(sec: Sec): Set<String> {
    var at = sec
    repeat(MAX_REFS) {
      val ref = at.ref ?: return at.links
      at = section(ref) ?: return emptySet()
    }
    return emptySet()
  }

  val mapsByName = maps.associateBy { it.name }
  val places = maps.associate { it.name to mutableListOf<PackPlace>() }
  val unknownMaps = linkedSetOf<String>()
  for (loc in locs) for (spot in loc.spots) {
    // By its exact name, else the one map of that name in other case (as the pack's files are found)
    val map = mapsByName[spot.map] ?: maps.singleOrNull { it.name.equals(spot.map, ignoreCase = true) }
    if (map == null) {
      unknownMaps += spot.map
      continue
    }
    val linked = loc.sections.flatMap { linksOf(it) }.distinct()
    if (linked.isEmpty()) continue
    places.getValue(map.name) += PackPlace(
      loc.name, loc.parent?.id.orEmpty(), spot.x.roundToInt(), spot.y.roundToInt(), spot.size ?: map.size, linked,
    )
  }
  if (unknownMaps.isNotEmpty()) notes += "Places on maps this variant doesn't have: ${unknownMaps.take(5).joinToString(", ")}"
  val tabs = tabsOf(variant, maps, notes)
  unparsed().forEach { (file, why) -> notes += "$file doesn't parse, left out: $why" }
  if (maps.isEmpty()) notes += "No maps found for this variant"
  val laid = maps.map { map ->
    val image = find(map.image, variant)
    if (image == null) notes += "Map ${map.name}: its image ${map.image} isn't in the pack"
    LaidMap(map.name, image, map.size, map.border, places.getValue(map.name))
  }
  val placed = places.values.flatten().flatMap { it.checks }.toSet()
  return PackLayout(
    laid,
    locations = table?.size,
    placed = table?.keys?.count { it in placed } ?: 0,
    unmatched = if (table == null) 0 else checks.count { it.links.isEmpty() },
    notes = cut(notes),
    locationsRead = locs.size,
    sectionsRead = locs.sumOf { it.sections.size },
    idEntries = idEntries.size,
    idStrings = idEntries.sumOf { it.second.size },
    idResolved = idEntries.count { (_, strings) -> strings.all { targets[it] != null } },
    idUnresolved = idUnresolved.map { (string, why) -> "$string: $why" },
    idNames = idNames.map { (name, why) -> "$name: $why" },
    tabs = tabs,
    sections = locs.flatMap { loc ->
      val above = generateSequence(loc) { it.parent }.take(MAX_DEPTH + 1).map { it.visibility }.filter { it.isNotEmpty() }.toList()
      loc.sections.filter { it.ref == null }.map { sec ->
        PackSection(codeOf(sec), (above + listOf(sec.visibility)).filter { it.isNotEmpty() })
      }
    },
    checkSections = firstSection.mapValues { (_, sec) -> codeOf(sec) },
  )
}

/** A section's code as PopTracker names it: `@`, its location's ID, `/`, its name (empty where it has none). */
private fun codeOf(sec: Sec): String = "@${sec.loc.id}/${sec.name.orEmpty()}"

// ---------------------------------------------------------------------------------------------------------- layouts

/** How deep a layout's nodes are followed at most, and how many are looked at in all (a loop's work isn't done). */
private const val MAX_LAYOUT_DEPTH = 128
private const val MAX_LAYOUT_NODES = 100_000

/**
 * The layouts of a layouts file by their names, as PopTracker's `Tracker:AddLayouts` takes them: each of its keys with
 * a node (an object with a `type`), or of its `layouts` (older packs'), or the file as one node with `content` (an older
 * pack's broadcast view, `tracker_broadcast`).
 */
internal fun layoutsIn(element: JsonElement): Map<String, JsonObject> {
  val fields = element as? JsonObject ?: return emptyMap()
  (fields["layouts"] as? JsonObject)?.let { return layoutNodes(it) }
  if (fields.text("type") != null && "content" in fields) return mapOf("tracker_broadcast" to fields)
  return layoutNodes(fields)
}

private fun layoutNodes(fields: JsonObject): Map<String, JsonObject> =
  fields.entries.mapNotNull { (key, value) -> (value as? JsonObject)?.takeIf { it.text("type") != null }?.let { key to it } }.toMap()

/** A layouts file: an object of layouts, each a node with a `type` (and nothing else), or one of the older shapes. */
internal fun looksLikeLayouts(element: JsonElement): Boolean {
  val fields = element as? JsonObject ?: return false
  if (fields["layouts"] is JsonObject || (fields.text("type") != null && "content" in fields)) return layoutsIn(fields).isNotEmpty()
  return fields.isNotEmpty() && layoutNodes(fields).size == fields.size
}

/**
 * The tabs of [variant]'s layouts and the maps of [maps] each one shows. Its layouts files are the ones its Lua names
 * in `Tracker:AddLayouts("…")`, else the JSON files that look like one; a layout's name a later file has again is that
 * file's (PopTracker replaces it). A tab is a `tabbed` node's `{"title": …, "content": …}`; it shows the maps the `map`
 * nodes below it name (`maps`), at any depth: through `content` (a node or a list of them), the tabs of `tabbed` nodes
 * and `layout` nodes (the layout their `key` names, not one they are inside of already). Each title once, in the
 * layouts' order (a title of several tabs with all their maps); the maps named as a place's map is (exactly, else the
 * only one in other case), the variant's only. A tab without a map isn't listed, nor one with a `map` node without
 * `maps` below it (that one shows every map: it tells none).
 */
private fun PackContents.tabsOf(variant: String, maps: List<PackMapDef>, notes: MutableList<String>): List<PackTab> {
  if (maps.isEmpty()) return emptyList()
  val layouts = linkedMapOf<String, JsonObject>()
  for (file in filesOf(variant, PackFileKind.LAYOUTS, notes, ::looksLikeLayouts)) json(file)?.let { layouts.putAll(layoutsIn(it)) }

  /** What is below a node: the maps its `map` nodes name, and whether one of them names none (it shows every map). */
  class Below {
    val named = linkedSetOf<String>()
    var every = false

    fun add(other: Below) {
      named += other.named
      every = every || other.every
    }
  }
  val tabs = linkedMapOf<String, Below>()
  // Each layout walked once (its tabs taken once): where a `layout` node names it again, what is below it is known
  val walked = mutableMapOf<String, Below>()
  var nodes = 0
  fun walk(element: JsonElement?, inside: Set<String>, depth: Int): Below {
    val below = Below()
    if (depth > MAX_LAYOUT_DEPTH || ++nodes > MAX_LAYOUT_NODES) return below
    when (element) {
      is JsonArray -> element.forEach { below.add(walk(it, inside, depth + 1)) }
      is JsonObject -> {
        when (element.text("type")) {
          "map" -> when (val list = element["maps"]) {
            is JsonArray -> below.named += list.mapNotNull { (it as? JsonPrimitive)?.takeIf { p -> p.isString }?.content?.trim() }
            else -> below.every = true
          }
          "layout" -> element.text("key")?.takeIf { it !in inside }?.let { key ->
            layouts[key]?.let { below.add(walked[key] ?: walk(it, inside + key, depth + 1).also { found -> walked[key] = found }) }
          }
          "tabbed" -> (element["tabs"] as? JsonArray).orEmpty().forEach { tab ->
            val fields = tab as? JsonObject ?: return@forEach
            // Its title before the tabs inside it, as the layout has them
            val title = (fields["title"] as? JsonPrimitive)?.takeIf { it.isString && it.content.isNotBlank() }?.content
            val shown = title?.let { tabs.getOrPut(it) { Below() } }
            val content = walk(fields["content"], inside, depth + 1)
            shown?.add(content)
            below.add(content)
          }
        }
        below.add(walk(element["content"], inside, depth + 1))
      }
      else -> {}
    }
    return below
  }
  layouts.forEach { (key, node) -> if (key !in walked) walked[key] = walk(node, setOf(key), 0) }

  val byName = maps.associateBy { it.name }
  return tabs.mapNotNull { (title, below) ->
    if (below.every) return@mapNotNull null
    val shown = below.named.mapNotNull { name -> (byName[name] ?: maps.singleOrNull { it.name.equals(name, ignoreCase = true) })?.name }.distinct()
    shown.takeIf { it.isNotEmpty() }?.let { PackTab(title, it) }
  }
}

/** At most [MAX_NOTES] notes, the rest counted in a last one. */
internal fun cut(notes: List<String>): List<String> =
  if (notes.size <= MAX_NOTES) notes else notes.take(MAX_NOTES) + "… and ${notes.size - MAX_NOTES} more"
