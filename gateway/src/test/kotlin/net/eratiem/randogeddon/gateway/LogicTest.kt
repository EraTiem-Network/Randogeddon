package net.eratiem.randogeddon.gateway

import io.ktor.client.request.post
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.install
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.routing.route
import io.ktor.server.routing.routing
import io.ktor.server.testing.testApplication
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.AvailableRequest
import net.eratiem.randogeddon.shared.AvailableSlot
import net.eratiem.randogeddon.shared.BlockedBy
import net.eratiem.randogeddon.shared.BlockedCheck
import net.eratiem.randogeddon.shared.BlockedItem
import net.eratiem.randogeddon.shared.BlockedItemFound
import net.eratiem.randogeddon.shared.BlockedItemRequest
import net.eratiem.randogeddon.shared.BlockedRequest
import net.eratiem.randogeddon.shared.BlockedState
import net.eratiem.randogeddon.shared.LocksFound
import net.eratiem.randogeddon.shared.LogicStatus
import org.junit.Assume.assumeFalse
import java.nio.file.Files
import java.nio.file.Path
import kotlin.io.path.createDirectories
import kotlin.io.path.createFile
import kotlin.io.path.readLines
import kotlin.io.path.writeText
import kotlin.test.AfterTest
import kotlin.test.BeforeTest
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertNull
import kotlin.test.assertTrue
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/** The script's answer of what blocks a check: the claw's check in slot 2 is reachable now. */
private const val BLOCKED_ANSWER = """{"blocked": {"slot": 1, "location": 10, "state": "BLOCKED", "by": "ANY", "needs": [""" +
  """{"item": 100, "player": 1, "at": [{"slot": 2, "location": 20, "state": "REACHABLE", "by": null, "needs": [], """ +
  """"more": 0, "enough": true, "note": null}], "copies": 1}], "more": 0, "enough": true, "note": null}}"""

/** [BLOCKED_ANSWER] as the gateway reads it. */
private val BLOCKED_CHAIN = BlockedCheck(
  slot = 1,
  location = 10,
  state = BlockedState.BLOCKED,
  by = BlockedBy.ANY,
  needs = listOf(
    BlockedItem(item = 100, player = 1, at = listOf(BlockedCheck(2, 20, BlockedState.REACHABLE)), copies = 1),
  ),
)

/** The script's answer where an item lies: one of its two copies is still to come, in slot 2's reachable check. */
private const val BLOCKED_ITEM_ANSWER = """{"blocked_item": {"item": {"item": 100, "player": 1, "at": [{"slot": 2, """ +
  """"location": 20, "state": "REACHABLE", "by": null, "needs": [], "more": 0, "enough": true, "note": null}], """ +
  """"copies": 1}, "placed": 2}}"""

/** [BLOCKED_ITEM_ANSWER] as the gateway reads it. */
private val BLOCKED_ITEM_FOUND = BlockedItemFound(
  BlockedItem(item = 100, player = 1, at = listOf(BlockedCheck(2, 20, BlockedState.REACHABLE)), copies = 1),
  placed = 2,
)

/**
 * Each session's logic with a shell script as `logic_run.py` (and `sh` as the interpreter): a session whose name says
 * so is never built, the others are and answer each question with its number, the first one late; one answers what
 * blocks a check (check 11 and item 101 after 1.5 s: longer than the usual wait here, not than the full one). Needs
 * sh, so it is skipped on Windows.
 */
class LogicTest {
  private lateinit var root: Path
  private lateinit var data: Path
  private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
  private lateinit var logic: Logic
  private lateinit var apworlds: Apworlds

  @BeforeTest
  fun setUp() {
    assumeFalse("needs sh", System.getProperty("os.name").startsWith("Windows"))
    root = Files.createTempDirectory("archipelago")
    data = Files.createTempDirectory("data")
    val home = root.resolve("0.6.8").createDirectories()
    home.resolve("MultiServer.py").createFile()
    home.resolve(LOGIC_RUN).writeText(
      """
      case "${'$'}1" in *never*) sleep 600;; esac
      case "${'$'}1" in *glued*)
        echo '[randogeddon-logic] {"ready": true, "slots": [1, 2], "mismatches": {"2": "Chest B: not reachable in sphere 1"}}'
        while read -r question; do
          echo "${'$'}question" >> "${'$'}(dirname "${'$'}1")/questions"
          echo
          printf 'a world prints dots...'
          echo '[randogeddon-logic] {"available": {"1": [7], "2": [8]}, "finishable": {"1": true, "2": false, "3": null}}'
        done
        exit 0;;
      esac
      case "${'$'}1" in *blocked*)
        echo '[randogeddon-logic] {"ready": true, "slots": [1, 2]}'
        while read -r question; do
          echo "${'$'}question" >> "${'$'}(dirname "${'$'}1")/questions"
          case "${'$'}question" in
            *'"blocked_item"'*'"item":101'*) sleep 1.5; echo '[randogeddon-logic] $BLOCKED_ITEM_ANSWER';;
            *'"blocked_item"'*'"item":404'*) echo '[randogeddon-logic] {"blocked_item": null}';;
            *'"blocked_item"'*) echo '[randogeddon-logic] $BLOCKED_ITEM_ANSWER';;
            *'"location":404'*) echo '[randogeddon-logic] {"blocked": null}';;
            *'"location":11'*) sleep 1.5; echo '[randogeddon-logic] $BLOCKED_ANSWER';;
            *) echo '[randogeddon-logic] $BLOCKED_ANSWER';;
          esac
        done
        exit 0;;
      esac
      echo '[randogeddon-logic] {"ready": true}'
      n=0
      while read -r question; do
        n=${'$'}((n+1))
        [ ${'$'}n = 1 ] && sleep 1.5
        echo "[randogeddon-logic] {\"available\": {\"1\": [${'$'}n]}}"
      done
      """.trimIndent()
    )
    val archipelago = Archipelago(root, "sh")
    val dirs = SessionDirs(data)
    val stages = SpoilerStages(dirs)
    for (id in listOf("never-built", "quick-fox", "calm-heron", "glued-fox", "blocked-owl")) {
      data.resolve("sessions/$id").createDirectories().resolve("AP_1.zip").createFile()
      stages.save(id, SpoilerStages.State(1, "0.6.8"))
    }
    apworlds = Apworlds(archipelago, data.resolve("apworlds"), null)
    logic = Logic(
      archipelago, dirs, apworlds, scope, atOnce = 1, stages = stages, answerTime = 1.seconds,
      blockedTime = 1.seconds, fullBlockedTime = 5.seconds,
    )
  }

  @AfterTest
  fun tearDown() {
    logic.stopAll()
    scope.cancel()
  }

  private suspend fun await(within: Duration = 5.seconds, what: () -> Boolean) = withTimeout(within) {
    while (!what()) delay(20.milliseconds)
  }

  private fun logged(id: String, text: String) = logic.log(id, 0)?.lines.orEmpty().any { text in it.text }

  @Test
  fun `ending a logic while it is built frees its build place and the library at once`() = runBlocking {
    logic.serverRunning("never-built")
    await { logged("never-built", "Building") }
    logic.stop("never-built")
    // A change of the library waits for no build any more
    withTimeout(2.seconds) { apworlds.syncAll() }
    // The one build place is free: the next session's logic is built
    logic.serverRunning("quick-fox")
    await { logic.progress("quick-fox")?.status == LogicStatus.RUNNING }
  }

  @Test
  fun `after a late answer, each question gets its own`() = runBlocking {
    logic.serverRunning("calm-heron")
    await { logic.progress("calm-heron")?.status == LogicStatus.RUNNING }
    val question = AvailableRequest(listOf(AvailableSlot(1, emptyList(), emptyList())))
    // The first answer comes after the wait
    assertNull(logic.available("calm-heron", question))
    // The late one is dropped: the second question's answer is the second
    assertEquals(mapOf(1 to listOf(2L)), logic.available("calm-heron", question)?.locations)
    val third = logic.available("calm-heron", question)
    assertEquals(mapOf(1 to listOf(3L)), third?.locations)
    // A logic that doesn't say whether the goals are in reach (before 0.24.4): none is known
    assertEquals(emptyMap(), third?.finishable)
  }

  @Test
  fun `an answer after what a world printed is taken, the mismatches come with every answer, said once`() = runBlocking {
    logic.serverRunning("glued-fox")
    await { logic.progress("glued-fox")?.status == LogicStatus.RUNNING }
    val slots = listOf(AvailableSlot(1, emptyList(), emptyList()), AvailableSlot(2, emptyList(), emptyList()))
    val answer = logic.available("glued-fox", AvailableRequest(slots, locks = LocksFound(9, listOf(77L))))
    assertEquals(mapOf(1 to listOf(7L), 2 to listOf(8L)), answer?.locations)
    assertEquals(mapOf(2 to "Chest B: not reachable in sphere 1"), answer?.mismatches)
    // Whether each goal is in reach; a slot it can't tell for has none
    assertEquals(mapOf(1 to true, 2 to false), answer?.finishable)
    // Only the asked slots'
    assertEquals(emptyMap(), logic.available("glued-fox", AvailableRequest(slots.take(1)))?.mismatches)
    val log = logic.log("glued-fox", 0)!!.lines.map { it.text }
    assertEquals(1, log.count { "Chest B" in it }, log.toString())
    assertTrue("a world prints dots..." in log, log.toString())
    assertTrue(log.none { it.isBlank() }, log.toString())
    // The question as the script reads it: the keys found, and its number
    val asked = data.resolve("sessions/glued-fox/questions").readLines().first()
    assertTrue(""""locks":{"slot":9,"items":[77]}""" in asked && """"id":1""" in asked, asked)
  }

  private val blockedQuestion = BlockedRequest(
    listOf(AvailableSlot(1, listOf(5L), emptyList()), AvailableSlot(2, emptyList(), listOf(21L))),
    slot = 1,
    location = 10,
    locks = LocksFound(9, listOf(77L)),
    depth = 3,
    most = 2,
  )

  @Test
  fun `what blocks a check is asked as the script reads it and answered with its chain`() = runBlocking<Unit> {
    logic.serverRunning("blocked-owl")
    await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    assertEquals(BLOCKED_CHAIN, logic.blocked("blocked-owl", blockedQuestion))
    // The slots and the keys found as for the available checks, the check and how far to follow it under "blocked"
    val asked = data.resolve("sessions/blocked-owl/questions").readLines().first()
    val expected = """{"slots":[{"slot":1,"items":[5],"checked":[]},{"slot":2,"items":[],"checked":[21]}],""" +
      """"locks":{"slot":9,"items":[77]},""" +
      """"blocked":{"slot":1,"location":10,"depth":3,"most":2,"full":false},"id":1}"""
    assertEquals(expected, asked)
  }

  @Test
  fun `a question resolved fully carries full and waits the longer time`() = runBlocking<Unit> {
    logic.serverRunning("blocked-owl")
    await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    // The script takes 1.5 s for check 11: longer than the usual wait (1 s here), not than the full one (5 s here)
    val slow = blockedQuestion.copy(location = 11)
    assertNull(logic.blocked("blocked-owl", slow))
    // The late answer of the one before is dropped: this one gets its own
    assertEquals(BLOCKED_CHAIN, logic.blocked("blocked-owl", slow.copy(full = true)))
    // Where an item lies alike
    val slowItem = itemQuestion.copy(item = 101)
    assertNull(logic.blockedItem("blocked-owl", slowItem))
    assertEquals(BLOCKED_ITEM_FOUND, logic.blockedItem("blocked-owl", slowItem.copy(full = true)))
    // Asked as the script reads it: whether fully beside how far
    val asked = data.resolve("sessions/blocked-owl/questions").readLines()
    assertEquals(4, asked.size, asked.toString())
    assertTrue(""""blocked":{"slot":1,"location":11,"depth":3,"most":2,"full":false}""" in asked[0], asked[0])
    assertTrue(""""blocked":{"slot":1,"location":11,"depth":3,"most":2,"full":true}""" in asked[1], asked[1])
    assertTrue(""""blocked_item":{"slot":1,"item":101,"depth":3,"most":2,"full":true}""" in asked[3], asked[3])
  }

  @Test
  fun `no chain without an answer for the slot or without a running logic`() = runBlocking<Unit> {
    // Not running
    assertNull(logic.blocked("blocked-owl", blockedQuestion))
    logic.serverRunning("blocked-owl")
    await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    // The logic has no answer for it
    assertNull(logic.blocked("blocked-owl", blockedQuestion.copy(location = 404)))
    // The next question gets its own answer
    assertEquals(BLOCKED_CHAIN, logic.blocked("blocked-owl", blockedQuestion))
  }

  @Test
  fun `the blocked route answers the chain, or 404`() {
    runBlocking {
      logic.serverRunning("blocked-owl")
      await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    }
    testApplication {
      application { install(ContentNegotiation) { json(ApiJson) } }
      routing { route("/internal/sessions/{id}") { logicQuestions(logic) } }
      suspend fun ask(id: String, request: BlockedRequest) = client.post("/internal/sessions/$id/logic/blocked") {
        contentType(ContentType.Application.Json)
        setBody(ApiJson.encodeToString(BlockedRequest.serializer(), request))
      }
      val answer = ask("blocked-owl", blockedQuestion)
      assertEquals(HttpStatusCode.OK, answer.status)
      assertEquals(BLOCKED_CHAIN, ApiJson.decodeFromString(BlockedCheck.serializer(), answer.bodyAsText()))
      // No answer for the slot; a session whose logic isn't running
      assertEquals(HttpStatusCode.NotFound, ask("blocked-owl", blockedQuestion.copy(location = 404)).status)
      assertEquals(HttpStatusCode.NotFound, ask("quick-fox", blockedQuestion).status)
    }
  }

  private val itemQuestion = BlockedItemRequest(
    listOf(AvailableSlot(1, listOf(5L), emptyList()), AvailableSlot(2, emptyList(), listOf(21L))),
    slot = 1,
    item = 100,
    locks = LocksFound(9, listOf(77L)),
    depth = 3,
    most = 2,
  )

  @Test
  fun `where an item lies is asked as the script reads it and answered with its checks`() = runBlocking<Unit> {
    logic.serverRunning("blocked-owl")
    await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    assertEquals(BLOCKED_ITEM_FOUND, logic.blockedItem("blocked-owl", itemQuestion))
    // The slots and the keys found as for the available checks, the item and how far to follow its checks under
    // "blocked_item"
    val asked = data.resolve("sessions/blocked-owl/questions").readLines().first()
    val expected = """{"slots":[{"slot":1,"items":[5],"checked":[]},{"slot":2,"items":[],"checked":[21]}],""" +
      """"locks":{"slot":9,"items":[77]},""" +
      """"blocked_item":{"slot":1,"item":100,"depth":3,"most":2,"full":false},"id":1}"""
    assertEquals(expected, asked)
  }

  @Test
  fun `no item's checks without an answer for the slot or without a running logic`() = runBlocking<Unit> {
    // Not running
    assertNull(logic.blockedItem("blocked-owl", itemQuestion))
    logic.serverRunning("blocked-owl")
    await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    // The logic has no answer for it
    assertNull(logic.blockedItem("blocked-owl", itemQuestion.copy(item = 404)))
    // The next question gets its own answer, a check's question too
    assertEquals(BLOCKED_ITEM_FOUND, logic.blockedItem("blocked-owl", itemQuestion))
    assertEquals(BLOCKED_CHAIN, logic.blocked("blocked-owl", blockedQuestion))
  }

  @Test
  fun `the blocked-item route answers where the item lies, or 404`() {
    runBlocking {
      logic.serverRunning("blocked-owl")
      await { logic.progress("blocked-owl")?.status == LogicStatus.RUNNING }
    }
    testApplication {
      application { install(ContentNegotiation) { json(ApiJson) } }
      routing { route("/internal/sessions/{id}") { logicQuestions(logic) } }
      suspend fun ask(id: String, request: BlockedItemRequest) =
        client.post("/internal/sessions/$id/logic/blocked-item") {
          contentType(ContentType.Application.Json)
          setBody(ApiJson.encodeToString(BlockedItemRequest.serializer(), request))
        }
      val answer = ask("blocked-owl", itemQuestion)
      assertEquals(HttpStatusCode.OK, answer.status)
      assertEquals(BLOCKED_ITEM_FOUND, ApiJson.decodeFromString(BlockedItemFound.serializer(), answer.bodyAsText()))
      // No answer for the slot; a session whose logic isn't running
      assertEquals(HttpStatusCode.NotFound, ask("blocked-owl", itemQuestion.copy(item = 404)).status)
      assertEquals(HttpStatusCode.NotFound, ask("quick-fox", itemQuestion).status)
    }
  }
}
