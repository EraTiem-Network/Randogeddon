package net.eratiem.randogeddon.webapp.api

import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import kotlinx.serialization.KSerializer
import net.eratiem.randogeddon.shared.AdminSessionView
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.BlockedItemNames
import net.eratiem.randogeddon.shared.BlockedItemStep
import net.eratiem.randogeddon.shared.BlockedStep
import net.eratiem.randogeddon.shared.BlockedWorking
import net.eratiem.randogeddon.shared.CheatView
import net.eratiem.randogeddon.shared.CommandRequest
import net.eratiem.randogeddon.shared.GameServerState
import net.eratiem.randogeddon.shared.LogLine
import net.eratiem.randogeddon.shared.LogLines
import net.eratiem.randogeddon.webapp.app.Platform
import net.eratiem.randogeddon.webapp.dashboard.percentEncoded

/** As many lines as the gateway keeps of a game server's output; the panel shows them a page at a time. */
private const val MAX_LOG_LINES = 10_000

/**
 * A Blocked check lookup's answer (since 0.24.18): the chain ([Done]), or, for one resolved fully that the tracker is
 * still working out, how long it has been at it ([Working]: ask the same question again).
 */
internal sealed interface BlockedAnswer<out T> {
  data class Done<T>(val value: T) : BlockedAnswer<T>
  data class Working(val working: BlockedWorking) : BlockedAnswer<Nothing>
}

/** The admin panel's view of session [id]'s game server: its state and log over one stream, and the actions. */
class AdminRepository(private val id: String) {
  private val _state = MutableStateFlow<GameServerState?>(null)
  val state: StateFlow<GameServerState?> = _state.asStateFlow()

  /** Why the gateway can't be reached; `null` while it can. */
  private val _problem = MutableStateFlow<String?>(null)
  val problem: StateFlow<String?> = _problem.asStateFlow()

  val log = mutableStateListOf<LogLine>()
  private var close: (() -> Unit)? = null

  fun start() {
    if (close != null) return
    close = Platform.events("api/sessions/$id/manage/stream", listOf("state", "log", "unreachable"), ::onEvent, onConnection = {})
  }

  fun stop() {
    close?.invoke()
    close = null
  }

  /** [action]: start, stop or restart; the error message, or `null`. */
  suspend fun control(action: String): String? = post("api/sessions/$id/manage/server/$action")

  suspend fun command(line: String): String? =
    post("api/sessions/$id/manage/command", ApiJson.encodeToString(CommandRequest.serializer(), CommandRequest(line)))

  /**
   * What blocks [slot]'s (its number) check [location] (its name), as the session's logic works it out: the chain, with
   * the checks' names along it where [checks]; else the refusal's words (the logic doesn't run, no such check). For its
   * Session-Managers, its support and Administrators; the answer may take up to half a minute. [full] (since 0.24.18):
   * resolved fully, which the tracker works out for up to five minutes: until it has the chain, the answer is
   * [BlockedAnswer.Working], and the same question is asked again.
   */
  internal suspend fun blocked(slot: Int, location: String, checks: Boolean, full: Boolean = false): Answer<BlockedAnswer<BlockedStep>> =
    blockedCall(
      "api/sessions/$id/manage/blocked?slot=$slot&location=${location.percentEncoded()}&checks=$checks${fullParameter(full)}",
      BlockedStep.serializer(),
    )

  /** The names of the items [slot] (its number) can be asked about ([blockedItem]); says nothing of where they lie. */
  internal suspend fun blockedItems(slot: Int): Answer<BlockedItemNames> =
    call("GET", "api/sessions/$id/manage/blocked/items?slot=$slot", null, BlockedItemNames.serializer())

  /**
   * Where [slot]'s item [item] (its name) still lies and what blocks those checks, as [blocked] answers for a check: the
   * item's copies still to come with the chain below each, the checks' names where [checks]; else the refusal's words.
   * [full] as for [blocked].
   */
  internal suspend fun blockedItem(slot: Int, item: String, checks: Boolean, full: Boolean = false): Answer<BlockedAnswer<BlockedItemStep>> =
    blockedCall(
      "api/sessions/$id/manage/blocked/item?slot=$slot&item=${item.percentEncoded()}&checks=$checks${fullParameter(full)}",
      BlockedItemStep.serializer(),
    )

  /** `&full=true` for a lookup resolved fully; nothing for the normal one (its question as before 0.24.18). */
  private fun fullParameter(full: Boolean): String = if (full) "&full=true" else ""

  /**
   * A Blocked check lookup at [path]: the chain decoded with [serializer], or the `202 Accepted` of a full lookup still
   * worked out ([BlockedWorking]). Told apart by their shape ([call] gives the body, not the status): a [BlockedWorking]
   * has none of the chain's fields, the chain none of its. The chain is tried first: a [BlockedWorking]'s small body
   * fails it at once, while a large chain tried as a [BlockedWorking] would be read through for nothing.
   */
  private suspend fun <T> blockedCall(path: String, serializer: KSerializer<T>): Answer<BlockedAnswer<T>> =
    call("GET", path, null) { body ->
      runCatching<BlockedAnswer<T>> { BlockedAnswer.Done(ApiJson.decodeFromString(serializer, body)) }
        .getOrElse { BlockedAnswer.Working(ApiJson.decodeFromString(BlockedWorking.serializer(), body)) }
    }

  private fun onEvent(type: String, data: String) {
    when (type) {
      "state" -> runCatching { ApiJson.decodeFromString(GameServerState.serializer(), data) }.onSuccess {
        _state.value = it
        _problem.value = null
      }
      "log" -> runCatching { ApiJson.decodeFromString(LogLines.serializer(), data) }.onSuccess { lines ->
        // After a gateway restart the numbers start at 1 again
        if (lines.lines.isNotEmpty() && log.isNotEmpty() && lines.lines.first().n <= log.last().n) log.clear()
        log.addAll(lines.lines)
        if (log.size > MAX_LOG_LINES) log.removeRange(0, log.size - MAX_LOG_LINES)
      }
      "unreachable" -> _problem.value = data
    }
  }
}

/**
 * What the admin panel loaded per session, kept while it is open: switching to a session shows its last state at once
 * (its sections load it again behind). The running sessions are loaded ahead, so the first switch doesn't wait either;
 * only a game server's log starts with its stream.
 */
class AdminCache(private val scope: CoroutineScope) {
  val views = mutableStateMapOf<String, AdminSessionView>()
  val cheats = mutableStateMapOf<String, CheatView>()
  private val repositories = mutableMapOf<String, AdminRepository>()

  /** Session [id]'s game server; its stream runs while it is shown, its state and log stay after. */
  fun repository(id: String): AdminRepository = repositories.getOrPut(id) { AdminRepository(id) }

  /**
   * Loads what isn't there yet of the sessions [ids], and forgets the sessions that are gone: the ones not in [all]
   * (the running ones; more than [ids] for someone who supports some: their pages load their own).
   */
  fun prefetch(ids: List<String>, all: Collection<String> = ids) {
    val kept = all.toSet()
    (views.keys - kept).forEach { views.remove(it) }
    (cheats.keys - kept).forEach { cheats.remove(it) }
    (repositories.keys - kept).forEach { repositories.remove(it)?.stop() }
    ids.forEach { id ->
      if (id !in views) scope.launch {
        val answer = call("GET", "api/sessions/$id/manage", null, AdminSessionView.serializer())
        if (answer is Answer.Ok && id !in views) views[id] = answer.value
      }
      if (id !in cheats) scope.launch {
        val answer = call("GET", "api/sessions/$id/manage/cheat", null, CheatView.serializer())
        if (answer is Answer.Ok && id !in cheats) cheats[id] = answer.value
      }
    }
  }
}
