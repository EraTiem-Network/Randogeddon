package net.eratiem.randogeddon.server.session

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull
import net.eratiem.randogeddon.server.util.logger
import java.lang.invoke.MethodHandles
import kotlin.time.Duration
import kotlin.time.Duration.Companion.minutes
import kotlin.time.Duration.Companion.seconds

private val logger = logger(MethodHandles.lookup().lookupClass())

/**
 * At most how long the session's logic works a chain resolved fully out, as the one who asks is told
 * ([net.eratiem.randogeddon.shared.BlockedWorking.most]): `logic_run.py`'s BLOCKED_FULL_SECONDS.
 */
const val FULL_BLOCKED_SECONDS = 300

/**
 * How long a full lookup's answer is kept once it is there: the same question asked again in that time (a second
 * person, the checks' names ticked) gets it without asking the logic again.
 */
val FULL_BLOCKED_KEPT = 2.minutes

/** How often a full lookup that is being worked out looks whether its session still has its logic. */
private val FULL_BLOCKED_LOOK = 2.seconds

/**
 * What a full lookup asks (since 0.24.18): what blocks [slot]'s check named [name] ([item] `false`), or where its item
 * named [name] still lies ([item] `true`). Whether the checks' names are shown isn't part of it: they are put in when
 * the answer is given.
 */
data class FullQuestion(val item: Boolean, val slot: Int, val name: String)

/** Where a full lookup stands, for the one who asks ([FullBlocked.ask]). [first]: they hear of this lookup the first time. */
sealed interface FullLookup<out A> {
  /** Being worked out, for [seconds] so far. */
  data class Working(val seconds: Int, val first: Boolean) : FullLookup<Nothing>

  /** Worked out: the logic's [answer]. */
  data class Done<A>(val answer: A, val first: Boolean) : FullLookup<A>

  /** It ended without an answer (none from the logic, or its session or logic ended): it goes. */
  data object NoAnswer : FullLookup<Nothing>

  /** Another question's lookup is still being worked out. */
  data object Busy : FullLookup<Nothing>
}

/**
 * A session's full lookups of what blocks a check or where an item lies (since 0.24.18): one at a time, as a job in
 * [scope], known by its [FullQuestion]. Such a lookup can take minutes, so whoever asks gets where it stands and asks
 * again ([ask]) until the answer is there. The first to find it done gets it, whatever was checked or received while it
 * was worked out (in a session being played that is always something); from then on it is kept for [kept] (by [now],
 * milliseconds) for the same question in the state it was first given for (after a release, a check or an item it is
 * asked anew), and a new question replaces it at once. While one is worked out the session's other questions to its
 * logic are held back ([running], see [LiveSession.askLogic]): the logic answers one question at a time.
 */
class FullBlocked(
  private val scope: CoroutineScope,
  private val kept: Duration = FULL_BLOCKED_KEPT,
  private val look: Duration = FULL_BLOCKED_LOOK,
  private val now: () -> Long = System::currentTimeMillis,
) {
  /** One lookup: its [question], when it [started], its [answer] once it is [doneAt] (`null` there: none). */
  private class Lookup(val question: FullQuestion, val started: Long) {
    lateinit var job: Job

    /**
     * The question to the logic (the session's state) its answer was first given for; `null`: not given yet. Written
     * and read under the lock only.
     */
    var givenFor: Any? = null

    @Volatile
    var answer: Any? = null

    /** When it ended; written after [answer], so an answer read after it is the final one. */
    @Volatile
    var doneAt: Long? = null

    /** Complete once it ended and what waited for it was asked (`after`). */
    val settled = CompletableDeferred<Unit>()

    /** Who has heard of it (by account), for the tracker's log: once per person and lookup. */
    val heard = mutableSetOf<String>()

    fun end(at: Long) {
      if (doneAt == null) doneAt = at
    }

    /** It goes: its job, waiting out [kept] by now, ends (not while what waited for it is still being asked). */
    fun forget() {
      if (settled.isCompleted) job.cancel()
    }
  }

  private val mutex = Mutex()

  @Volatile
  private var current: Lookup? = null

  /** A lookup is being worked out now: the session's other questions to its logic wait. */
  val running: Boolean get() = current?.let { it.doneAt == null } == true

  /**
   * [question] asked by [who] (an account's ID), [asked] the question to the logic as the session's state makes it now
   * (every slot's items and checked locations, the keys found): no lookup of it yet (or one kept beyond [kept], a done
   * one of another question, or one whose answer was given before for another state than [asked]: something was
   * checked or received since, so it may be out of date) -> it starts ([start] asks the logic; [alive]: whether its
   * session and logic are still there, looked at every few seconds: the lookup ends without an answer when not;
   * [after]: called once right after it is done, with an answer or not) and is [FullLookup.Working]; one of it -> where
   * it stands ([FullLookup.Working] whatever the state does; [FullLookup.Done] with the answer, the first time whatever
   * the state is now, which it is kept for from then on; or [FullLookup.NoAnswer], after which it goes); one of another
   * question still worked out -> [FullLookup.Busy].
   */
  suspend fun <A : Any> ask(
    question: FullQuestion,
    asked: Any,
    who: String,
    alive: suspend () -> Boolean,
    after: suspend () -> Unit = {},
    start: suspend () -> A?,
  ): FullLookup<A> = mutex.withLock {
    val at = now()
    current?.let { lookup ->
      // Read once: the answer, written before it, is final where it is set
      val doneAt = lookup.doneAt
      if (doneAt == null) {
        if (lookup.question != question) return@withLock FullLookup.Busy
        return@withLock FullLookup.Working(((at - lookup.started) / 1000).toInt(), lookup.heard.add(who))
      }
      val givenFor = lookup.givenFor
      when {
        lookup.question != question || at - doneAt >= kept.inWholeMilliseconds -> {
          lookup.forget()
          current = null
        }
        lookup.answer == null -> {
          lookup.forget()
          current = null
          return@withLock FullLookup.NoAnswer
        }
        // Given before, for another state than now's: something was checked or received since (a release, say)
        givenFor != null && givenFor != asked -> {
          lookup.forget()
          current = null
        }
        else -> {
          // The first to find it done gets it whatever changed while it was worked out; it is kept for that state
          if (givenFor == null) lookup.givenFor = asked
          @Suppress("UNCHECKED_CAST")
          return@withLock FullLookup.Done(lookup.answer as A, lookup.heard.add(who))
        }
      }
    }
    val lookup = Lookup(question, at)
    lookup.heard += who
    lookup.job = scope.launch { work(lookup, alive, after, start) }
    // A job that never ran (its scope ended), or was cancelled, ended all the same
    lookup.job.invokeOnCompletion {
      lookup.end(now())
      lookup.settled.complete(Unit)
    }
    current = lookup
    FullLookup.Working(0, first = true)
  }

  /**
   * [lookup] worked out: [start]'s answer, unless [alive] says its session or logic ended first; then [after], and
   * after [kept] it goes (unless another took its place).
   */
  private suspend fun work(lookup: Lookup, alive: suspend () -> Boolean, after: suspend () -> Unit, start: suspend () -> Any?) {
    try {
      coroutineScope {
        val asking = launch { lookup.answer = start() }
        while (asking.isActive) {
          withTimeoutOrNull(look) { asking.join() }
          if (asking.isActive && !alive()) asking.cancel()
        }
      }
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      logger.warn("A full lookup of {} ended without an answer: {}", lookup.question, e.message)
    } finally {
      lookup.end(now())
    }
    try {
      after()
    } catch (e: CancellationException) {
      throw e
    } catch (e: Exception) {
      logger.debug("Could not ask what waited for a full lookup: {}", e.message)
    } finally {
      lookup.settled.complete(Unit)
    }
    delay(kept)
    mutex.withLock { if (current === lookup) current = null }
  }

  /** The lookup being worked out ends without an answer (its session ends). */
  fun cancel() {
    current?.let { it.job.cancel() }
  }

  /** Waits until the current lookup is done (with an answer or not) and what waited for it was asked; for the tests. */
  internal suspend fun settled() {
    current?.settled?.await()
  }
}
