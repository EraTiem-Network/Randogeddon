package net.eratiem.randogeddon.sharedjs

import kotlin.test.Test
import kotlin.test.assertContentEquals
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.German
import net.eratiem.randogeddon.shared.i18n.fileSize

/** The new session's page from the library (0.25.9): its form by JSON in and out, what it shows, the generation. */
class NewSessionTest {
  private val en = texts("en")

  private val overview = assertNotNull(
    decodeAdminOverview(
      """{"sessions": [{"id": "Testrun", "seedName": "1", "title": "Thursday Testrun", "status": "live"}],
      "apVersions": ["0.6.4", "0.6.3"], "people": [{"id": "u-alice", "name": "Alice"}, {"id": "u-bob", "name": "Bob"}],
      "capacity": 4, "suggestedId": "friday-chaos", "taken": ["hidden-run"], "inUse": 1, "left": 1}""",
    ),
  )

  private val picked = """[{"fileName": "alice.yaml", "content": "name: Alice"},
    {"fileName": "bob.yaml", "content": "name: Bob"}]"""

  private val inspected = """{"worlds": [{"fileName": "alice.yaml", "name": "Alice", "game": "Hollow Knight"},
    {"fileName": "bob.yaml", "name": "Bob", "game": "Celeste"}]}"""

  @Test
  fun `the head and the ID as typed`() {
    val head = newSessionHead(en, overview)
    assertEquals("friday-chaos", head.suggested)
    assertEquals(English.sessionAdmin.mayCreate(1), head.mayCreate)
    assertEquals("friday-chaos-", sessionIdTyped("  Friday Chaos "))
    assertEquals("friday-chaos", sessionIdChosen("friday-chaos-"))
    assertEquals(English.sessionAdmin.taken, sessionIdProblem(en, "hidden-run", overview))
    assertNull(sessionIdProblem(en, "friday-chaos", overview))
    assertEquals("/api/sessions/new/id?id=friday-chaos", idCheckPath("friday-chaos"))
    assertEquals("+new", newPage())
  }

  @Test
  fun `the form goes in and out as JSON and shows its slots`() {
    val form = assertNotNull(newSessionForm(overview).withPicked(picked))
    assertNull(form.withPicked("not json"))
    assertEquals(2, form.yamlCount)
    assertEquals("0.6.4", form.version)
    assertTrue(form.inspectBody().contains("\"locks\":false"))
    val checked = assertNotNull(form.withInspected(inspected))
    assertFalse(checked.again)
    assertNull(form.withInspected("[]"))
    val filled = checked.form.withUsers("Alice", arrayOf("u-alice")).withUsers("Bob", arrayOf("u-bob"))
    val view = newSessionView(en, filled, overview, administrator = false, ready = true)
    assertTrue(view.canGenerate)
    assertEquals(2, view.slots.size)
    val alice = view.slots[0]
    assertEquals("HK", alice.initials)
    assertEquals(listOf("Alice"), alice.chips.map { it.text })
    assertContentEquals(arrayOf("u-bob"), alice.choices.map { it.id }.toTypedArray())
    assertNull(alice.lock)
    assertEquals(3, view.selects.size)
    assertEquals(5, view.selects[0].meanings.size)
    assertEquals("auto", view.selects[0].value)
    assertFalse(filled.same(checked.form))
    assertTrue(filled.same(filled.withUsers("Alice", arrayOf("u-alice"))))
    val body = filled.createBody("friday-chaos")
    assertTrue(body.contains("\"id\":\"friday-chaos\""))
    assertTrue(body.contains("\"userIds\":[\"u-alice\"]"))
  }

  @Test
  fun `locks by their codes and keys as the form writes them`() {
    val form = assertNotNull(newSessionForm(overview).withPicked(picked)).withInspected(inspected)!!.form
      .withUsers("Alice", arrayOf("u-alice")).withUsers("Bob", arrayOf("u-bob")).withLocks(true)
    val open = form.withChoice("Alice", "open")
    val view = newSessionView(en, open, overview, administrator = false, ready = true)
    assertEquals("open", view.slots[0].lock?.choice)
    assertEquals("locked", view.slots[1].lock?.choice)
    val keys = assertNotNull(view.slots[1].keyChoices)
    assertNull(keys[0].value)
    assertEquals("1-2", keys[5].value)
    assertEquals("1-2", newSessionView(en, open.withKeys("Bob", "1-2"), overview, false, true).slots[1].keys)
    val back = open.withKeys("Bob", "1-2").withKeys("Bob", null)
    assertNull(newSessionView(en, back, overview, false, true).slots[1].keys)
    assertEquals(listOf<Int?>(null, 1), view.slots[0].syncs.map { it.value })
    assertEquals(English.sessionAdmin.lockChance, newSessionTexts(en).lock("random"))
    assertTrue(view.usesLocks)
  }

  @Test
  fun `a creation decodes, its refusal is worded, its log asks on`() {
    assertNull(decodeCreation(en, ""))
    val running = assertNotNull(
      decodeCreation(
        en, """{"id": "friday-chaos", "state": "running", "progress": {"stage": "FILLING", "percent": 40}}""",
      ),
    )
    assertTrue(running.running)
    assertNull(running.startedAt)
    val view = generationView(en, running.progress, 1000.0, null, 6000.0)
    assertEquals(English.sessionAdmin.generationTime("0:05"), view.time)
    assertEquals("var(--c-ok)", view.pillColor)
    assertEquals(listOf("done", "current", "todo", "todo"), view.steps.map { it.state })
    val done = assertNotNull(
      decodeCreation(en, """{"id": "friday-chaos", "state": "done", "created": {"id": "friday-chaos", "seedName": "1",
        "locked": ["Bob"]}, "startedAt": 5}"""),
    )
    assertEquals("friday-chaos", done.createdId)
    assertContentEquals(arrayOf("Bob"), done.locked)
    assertEquals(5.0, done.startedAt)
    val failed = assertNotNull(
      decodeCreation(
        en, """{"id": "x", "state": "failed", "error": {"message": "Generation failed", "detail": "boom"}}""",
      ),
    )
    assertEquals("Generation failed", failed.error)
    assertEquals("boom", failed.detail)
    val refused = refusal(en, 409, """{"message": "Bad seed", "detail": "no zip"}""")
    assertEquals("Bad seed", refused.message)
    assertEquals("no zip", refused.detail)
    assertEquals(English.common.serverUnreachable, refusal(en, 0, "").message)
    val lines = """{"lines": [{"n": 1, "ts": 0, "text": "${'$'} python Generate.py"},
      {"n": 2, "ts": 0, "text": "Filling"}], "last": 2}"""
    val first = withGenerationPart(generationLog(), lines)
    assertFalse(first.again)
    assertTrue(first.log.newestFirst()[1].gateway)
    assertFalse(first.log.newestFirst()[0].gateway)
    // Started over: from the start, at once
    val over = withGenerationPart(first.log, """{"lines": [], "last": 0}""")
    assertTrue(over.again)
    assertEquals(0.0, over.log.last)
    assertEquals(first.log, withGenerationPart(first.log, "nope").log)
    assertEquals("/api/sessions/new/creation/friday-chaos/log.txt", creationLogFile("friday-chaos"))
  }

  @Test
  fun `the page's texts are the language's, by the same names`() {
    val de = texts("de")
    assertEquals(German.sessionAdmin.newSession, newSessionTexts(de).newSession)
    assertEquals(German.sessionAdmin.cancelGeneration, newSessionTexts(de).cancelGeneration)
    assertEquals(German.tips.lockSwitch, newSessionTips(de).lockSwitch)
    assertEquals(German.sessionAdmin.removeAll(3), removeQuestion(de, null, 3).text)
    assertTrue(removeQuestion(de, "bob.yaml", 3).danger)
    assertFalse(hostedQuestion(de).danger)
    val tooLarge = German.sessionAdmin.yamlsTooLarge("a.yaml", German.fileSize(8L * 1024 * 1024))
    assertEquals(tooLarge, yamlsTooLarge(de, arrayOf("a.yaml")))
    assertEquals(English.sessionAdmin.fileUnreadable("a.zip"), pickProblem(en, "a.zip", "unreadable", 1.0))
    val js: dynamic = newSessionTexts(texts("en"))
    assertEquals(English.sessionAdmin.generationLog, js.generationLog)
  }
}
