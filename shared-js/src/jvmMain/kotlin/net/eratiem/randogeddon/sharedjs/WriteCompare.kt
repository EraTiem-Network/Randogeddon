package net.eratiem.randogeddon.sharedjs

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AutoDelete
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedNote
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.GenerationStep
import net.eratiem.randogeddon.shared.PackLogicStatus
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.TimeOut
import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.ProblemTexts
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.age
import net.eratiem.randogeddon.shared.i18n.ago
import net.eratiem.randogeddon.shared.i18n.decimal
import net.eratiem.randogeddon.shared.i18n.duration
import net.eratiem.randogeddon.shared.i18n.fileSize
import net.eratiem.randogeddon.shared.i18n.number
import net.eratiem.randogeddon.shared.i18n.texts
import java.io.File
import java.lang.reflect.InvocationTargetException
import java.lang.reflect.Method

/**
 * What the web app's TypeScript is compared with while `shared` moves there (`web/src/lib/shared/kotlin.test.ts`),
 * written into the folder in [args] (`:shared-js:writeCompare`): `texts.json` (every text of every language, those
 * with something in them called with every kind of value), `themes.css` and `fonts.css`.
 */
fun main(args: Array<String>) {
  val out = File(requireNotNull(args.singleOrNull()) { "Usage: WriteCompare <folder>" })
  out.mkdirs()
  out.resolve("themes.css").writeText(themesCss())
  out.resolve("fonts.css").writeText(fontsCss())
  out.resolve("texts.json").writeText(JsonObject(Language.entries.associate { it.code to texts(it).dump() }).toString())
}

/** The web app has no use for these: the server's mails, and words that never came. */
private val NOT_THE_WEBS = setOf("mails", "next")

private fun Texts.dump(): JsonElement {
  val groups = Texts::class.java.methods
    .filter { it.parameterCount == 0 && it.returnType.isInterface && it.name.startsWith("get") }
    .associateBy { it.member }.filterKeys { it !in NOT_THE_WEBS }
  return JsonObject(
    groups.mapValues { (_, group) -> dumpGroup(group.returnType, group.invoke(this)) } + ("formatting" to formatting()),
  )
}

/** A property by its name, a function by its own. */
private val Method.member: String
  get() = if (parameterCount == 0) name.removePrefix("get").replaceFirstChar { it.lowercase() } else name

/** A plain text as it is; a function as its calls: `[[arguments, text], …]`. */
private fun dumpGroup(type: Class<*>, group: Any): JsonElement = JsonObject(
  type.methods.sortedBy { it.name }.associate { method ->
    method.member to when {
      method.parameterCount == 0 -> json(method.invoke(group))
      type == ProblemTexts::class.java && method.name == "text" -> dumpProblems(group as ProblemTexts)
      else -> JsonArray(calls(method).mapNotNull { call(method, group, it) })
    }
  },
)

private fun call(method: Method, group: Any, args: List<Any?>): JsonElement? = try {
  JsonArray(listOf(JsonArray(args.map(::json)), json(method.invoke(group, *args.toTypedArray()))))
} catch (e: InvocationTargetException) {
  // A `null` where the text takes none
  if (e.cause is NullPointerException && null in args) null else throw e
}

/** Every combination of the values worth trying; with many parameters fewer of the plain ones. */
private fun calls(method: Method): List<List<Any?>> {
  val many = method.parameterCount > 3
  return method.parameterTypes.foldIndexed(listOf(emptyList())) { i, calls, type ->
    val values: List<Any?> = when {
      type == String::class.java -> if (many) listOf("Name $i", null) else listOf("Name $i", "", " ", null)
      type == Int::class.javaPrimitiveType -> if (many) listOf(1, 40 + i) else listOf(-1, 0, 1, 2, 3, 40 + i, 12_345)
      type == Long::class.javaPrimitiveType -> listOf(0L, 1L, 2L, 40L + i)
      type == Boolean::class.javaPrimitiveType -> listOf(true, false)
      type.isEnum -> type.enumConstants.toList() + null
      else -> error("${method.name}: no values for ${type.name}")
    }
    calls.flatMap { call -> values.map { call + it } }
  }
}

private val PROBLEM_VALUES = listOf(
  "name", "id", "address", "provider", "roles", "status", "reason", "running", "limit", "capacity", "names", "ids",
  "version", "versions", "slots", "max", "sure", "chance", "least", "most", "suspects", "slot", "value", "days", "n",
  "action", "file", "files", "game", "until", "until_ms", "lines", "at", "count", "time", "seconds", "minutes",
).associateWith { "<$it>" }

private fun dumpProblems(problems: ProblemTexts): JsonElement {
  val values = listOf(
    PROBLEM_VALUES,
    PROBLEM_VALUES + mapOf("roles" to "manager,support", "action" to "KEY_HINT", "reason" to "", "n" to "1"),
    PROBLEM_VALUES + mapOf("roles" to "nobody", "action" to "key_hint", "max" to "1"),
    emptyMap(),
  )
  return JsonArray(
    Problem.entries.flatMap { problem ->
      values.map { args ->
        val given = JsonArray(listOf(json(problem), JsonObject(args.mapValues { json(it.value) })))
        JsonArray(listOf(given, json(problems.text(problem, args))))
      }
    },
  )
}

private fun Texts.formatting(): JsonElement {
  val counts = listOf(0L, 1L, 999L, 1_000L, 12_345L, 1_234_567L, -5L, -1_234L)
  val decimals = listOf(0.0, 0.04, 0.05, 0.45, 12.34, 12.35, 99.95, 100.0, -0.04, -1.25, 1234.56)
  val times = listOf(
    -5L, 0L, 1L, 30_000L, 59_999L, 60_000L, 3_599_999L, 3_600_000L, 15_120_000L, 86_399_999L, 86_400_000L, 273_600_000L,
  )
  val now = 10_000_000_000L
  fun <T> of(values: List<T>, words: (T) -> String) =
    JsonArray(values.map { JsonArray(listOf(JsonArray(listOf(json(it))), json(words(it)))) })
  return JsonObject(
    mapOf(
      "number" to of(counts) { number(it) },
      "decimal" to of(decimals) { decimal(it) },
      "fileSize" to of(listOf(0L, 840L, 1_023L, 1_024L, 90_624L, 1_048_575L, 4_404_019L)) { fileSize(it) },
      "duration" to of(times) { duration(it) },
      "age" to of(times) { age(it) },
      "ago" to JsonArray(
        (times.map { now - it } + null).map {
          JsonArray(listOf(JsonArray(listOf(json(it), json(now))), json(ago(it, now))))
        },
      ),
    ),
  )
}

/** Enums by the codes the web app names them by (`web/src/lib/shared/codes.ts`). */
private fun json(value: Any?): JsonElement = when (value) {
  null -> JsonNull
  is String -> JsonPrimitive(value)
  is Char -> JsonPrimitive(value.toString())
  is Number -> JsonPrimitive(value)
  is Boolean -> JsonPrimitive(value)
  is List<*> -> JsonArray(value.map(::json))
  is Pair<*, *> -> JsonArray(listOf(json(value.first), json(value.second)))
  is Language -> JsonPrimitive(value.code)
  is Theme -> JsonPrimitive(value.code)
  is AutoDelete -> JsonPrimitive(value.code)
  is TimeOut -> ApiJson.encodeToJsonElement(TimeOut.serializer(), value)
  is PackLogicStatus, is BlockedBy, is BlockedNote, is BlockedState, is GenerationStep, is GenerationStage, is Problem ->
    JsonPrimitive((value as Enum<*>).name)
  is Enum<*> -> JsonPrimitive(value.name.lowercase())
  else -> error("No JSON for ${value::class}")
}
