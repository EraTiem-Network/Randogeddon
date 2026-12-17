package net.eratiem.randogeddon.shared.web.manage.newsession

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFalse
import kotlin.test.assertNotNull
import kotlin.test.assertNull
import kotlin.test.assertTrue
import net.eratiem.randogeddon.shared.AdminOverview
import net.eratiem.randogeddon.shared.ApiError
import net.eratiem.randogeddon.shared.ApiJson
import net.eratiem.randogeddon.shared.CreateSessionRequest
import net.eratiem.randogeddon.shared.GenerationProgress
import net.eratiem.randogeddon.shared.GenerationStage
import net.eratiem.randogeddon.shared.GenerationStep
import net.eratiem.randogeddon.shared.InspectRequest
import net.eratiem.randogeddon.shared.InspectResult
import net.eratiem.randogeddon.shared.KeyRange
import net.eratiem.randogeddon.shared.MINECRAFT_DIG
import net.eratiem.randogeddon.shared.PlandoModule
import net.eratiem.randogeddon.shared.Problem
import net.eratiem.randogeddon.shared.SeedInfo
import net.eratiem.randogeddon.shared.SeedSlot
import net.eratiem.randogeddon.shared.SessionEntry
import net.eratiem.randogeddon.shared.UploadedYaml
import net.eratiem.randogeddon.shared.UserRef
import net.eratiem.randogeddon.shared.YamlWorld
import net.eratiem.randogeddon.shared.i18n.English
import net.eratiem.randogeddon.shared.i18n.fileSize

/** A new session's form (0.25.9): what the old app's manage/NewSession.kt shows, changes and sends. */
class NewSessionTest {
  private val t = English
  private val s = English.sessionAdmin

  private val overview = AdminOverview(
    sessions = listOf(SessionEntry("Testrun", "1", title = "Thursday Testrun")),
    apVersions = listOf("0.6.4", "0.6.3"),
    people = listOf(UserRef("u-alice", "Alice"), UserRef("u-bob", "Bob"), UserRef("u-erin", null, "erin@example.org")),
    capacity = 4,
    suggestedId = "friday-chaos",
    taken = listOf("hidden-run"),
    inUse = 2,
    left = 2,
  )

  private val yamls = listOf(UploadedYaml("alice.yaml", "name: Alice"), UploadedYaml("bob.yaml", "name: Bob"))
  private val worlds = listOf(
    YamlWorld("alice.yaml", "Alice", "Hollow Knight"),
    YamlWorld("bob.yaml", "Bob", "Celeste"),
    YamlWorld("bob.yaml", "Bob-2", "Celeste"),
  )

  /** Three slots checked, each played by someone. */
  private fun filled(): NewSessionForm = newSessionForm(overview).withPicked(yamls)!!
    .withInspected(InspectResult(worlds)).form
    .withUsers("Alice", listOf("u-alice")).withUsers("Bob", listOf("u-bob")).withUsers("Bob-2", listOf("u-erin"))

  private fun request(form: NewSessionForm, id: String = "friday-chaos"): CreateSessionRequest =
    ApiJson.decodeFromString(CreateSessionRequest.serializer(), createBody(form, id))

  @Test
  fun `the head says what the user may create and the ID's problems`() {
    val head = newSessionHead(t, overview)
    assertEquals(s.newSessionSubtitle(4), head.subtitle)
    assertFalse(head.full)
    assertFalse(head.atLimit)
    assertEquals(s.mayCreate(2), head.mayCreate)
    assertEquals("…", newSessionHead(t, null).subtitle)
    assertTrue(newSessionHead(t, overview.copy(inUse = 4)).full)
    assertTrue(newSessionHead(t, overview.copy(left = 0)).atLimit)
    assertNull(newSessionHead(t, overview.copy(left = null)).mayCreate)
    assertNull(idProblem(t, "", overview))
    assertNull(idProblem(t, "friday-chaos", overview))
    assertEquals(s.taken, idProblem(t, "hidden-run", overview))
    val listed = overview.copy(sessions = listOf(SessionEntry("morning-run", "2", title = "Morning Run")))
    assertEquals(s.taken, idProblem(t, "morning-run", listed))
    assertNotNull(idProblem(t, "ab", overview))
    assertEquals("/api/sessions/new/id?id=friday-chaos", idCheckPath("friday-chaos"))
  }

  @Test
  fun `YAMLs picked again replace the ones of the same name, and too many together are refused`() {
    val form = newSessionForm(overview).withPicked(yamls)!!
    assertEquals("0.6.4", form.version)
    val again = form.withPicked(listOf(UploadedYaml("bob.yaml", "name: Bob again")))!!
    assertEquals(listOf("alice.yaml", "bob.yaml"), again.yamls.map { it.fileName })
    assertEquals("name: Bob again", again.yamls[1].content)
    assertNull(form.withPicked(listOf(UploadedYaml("huge.yaml", "x".repeat(YAML_BYTES.toInt())))))
    assertEquals(s.yamlsTooLarge("huge.yaml", t.fileSize(YAML_BYTES)), yamlsTooLarge(t, listOf("huge.yaml")))
    assertEquals(s.fileTooLarge("big.zip", t.fileSize(SEED_BYTES)), pickProblem(t, "big.zip", "too-large", SEED_BYTES))
    assertEquals(s.fileUnreadable("gone.yaml"), pickProblem(t, "gone.yaml", "unreadable", YAML_BYTES))
    val body = ApiJson.decodeFromString(InspectRequest.serializer(), form.withUsesLocks(true).inspectBody())
    assertEquals(InspectRequest(yamls, "0.6.4", locks = true), body)
  }

  @Test
  fun `the check's answer gives the slots, and files that aren't player YAMLs are left out and checked again`() {
    val form = newSessionForm(overview).withPicked(yamls + UploadedYaml("notes.txt", "hello"))!!
    val refusal = ApiError("Not a player YAML.", Problem.YAML_NOT_PLAYER, mapOf("file" to "notes.txt"))
    val first = form.withInspected(InspectResult(emptyList(), listOf(refusal), invalid = listOf("notes.txt")))
    assertTrue(first.again)
    assertEquals(listOf("alice.yaml", "bob.yaml"), first.form.yamls.map { it.fileName })
    val view = newSessionView(t, first.form, overview, administrator = false, ready = true)
    assertEquals(1, view.refused.size)
    assertEquals(s.notAdded(word(t, refusal)), view.refused[0])
    val second = first.form.withInspected(InspectResult(worlds))
    assertFalse(second.again)
    assertEquals(3, second.form.worlds.size)
    // Only files that aren't YAMLs: nothing left, no check
    val none = newSessionForm(overview).withPicked(listOf(UploadedYaml("notes.txt", "hello")))!!
      .withInspected(InspectResult(emptyList(), listOf(refusal), invalid = listOf("notes.txt")))
    assertFalse(none.again)
    assertTrue(none.form.yamls.isEmpty())
    assertEquals(listOf("Down"), first.form.withInspectFailed("Down").problems.map { it.message })
  }

  @Test
  fun `a YAML whose game has no APWorld waits, the others are slots`() {
    val missing = ApiError("No APWorld.", Problem.NO_APWORLD, mapOf("game" to "Celeste"))
    val form = filled().withInspected(InspectResult(worlds, listOf(missing))).form
    assertEquals(setOf("bob.yaml"), form.waitingFiles)
    assertEquals(listOf("Alice"), form.usable.map { it.name })
    val view = newSessionView(t, form, overview, administrator = true, ready = true)
    assertTrue(view.waiting)
    assertEquals("${s.missingApworlds("bob.yaml (Celeste)", "0.6.4")} ${s.uploadThem}", view.missing)
    assertTrue(view.problems.isEmpty())
    assertEquals(
      "${s.missingApworlds("bob.yaml (Celeste)", "0.6.4")} ${s.askAdministrator}",
      newSessionView(t, form, overview, administrator = false, ready = true).missing,
    )
    // Generated without it
    assertTrue(view.canGenerate)
    assertEquals(listOf("alice.yaml"), request(form).yamls.map { it.fileName })
  }

  @Test
  fun `removing YAMLs, the last one takes the slots and their players with it`() {
    val form = filled()
    val one = form.withoutYaml("bob.yaml")
    assertEquals(listOf("alice.yaml"), one.yamls.map { it.fileName })
    assertEquals(3, one.worlds.size)
    val none = form.withoutYaml(null)
    assertTrue(none.yamls.isEmpty() && none.worlds.isEmpty() && none.users.isEmpty())
    assertEquals(s.removeAll(2) to t.apworlds.yesRemove, removeQuestion(t, null, 2))
    assertEquals(s.removeFile("bob.yaml"), removeQuestion(t, "bob.yaml", 2).first)
  }

  @Test
  fun `the form's view shows the slots with their players and every slot needs one`() {
    val form = newSessionForm(overview).withPicked(yamls)!!.withInspected(InspectResult(worlds)).form
      .withUsers("Alice", listOf("u-alice", "u-erin"))
    val view = newSessionView(t, form, overview, administrator = false, ready = true)
    assertEquals(s.stepYamls, view.step)
    assertTrue(view.addYamls && view.clearAll && !view.useSeed)
    assertEquals(listOf("Hollow Knight", "Celeste"), view.chips.map { it.games })
    assertEquals(listOf("Alice", "Bob", "Bob-2"), view.slots.map { it.name })
    val alice = view.slots[0]
    assertEquals("Hollow Knight · alice.yaml", alice.line)
    assertEquals(listOf("Alice", s.invitedName("erin@example.org")), alice.chips.map { it.text })
    assertEquals(listOf("u-bob"), alice.choices.map { it.id })
    assertEquals(s.addAnother, alice.placeholder)
    assertNull(alice.direct)
    assertNull(alice.lock)
    assertEquals(s.slotsWithoutPlayer("Bob, Bob-2"), view.unplayed)
    assertFalse(view.canGenerate)
    assertNotNull(view.locks)
    assertNull(view.bar)
    assertEquals(listOf("pointHints", "autoHints", "cheatHints"), view.checks.map { it.key })
    assertTrue(view.hintNumbers.isEmpty())
    assertEquals(listOf("0.6.4", "0.6.3"), view.versions)
    assertNull(view.versionLabel)
    assertEquals(4, view.plando.size)
    assertEquals(s.generateAndStart, view.generate)
    assertNull(view.noRelease)
    val noRelease = overview.copy(apVersions = emptyList())
    assertEquals(t.apworlds.noRelease, newSessionView(t, form, noRelease, false, true).noRelease)
    assertTrue(newSessionView(t, filled(), overview, administrator = false, ready = true).canGenerate)
    assertFalse(newSessionView(t, filled(), overview, administrator = false, ready = false).canGenerate)
  }

  @Test
  fun `hosted clears the players and opens it to all, a Minecraft server here is an Administrator's`() {
    val dig = listOf(YamlWorld("alice.yaml", "Alice", "Hollow Knight"), YamlWorld("dig.yaml", "Digger", MINECRAFT_DIG))
    val form = newSessionForm(overview).withPicked(yamls)!!.withInspected(InspectResult(dig)).form
      .withUsers("Alice", listOf("u-alice")).withUsers("Digger", listOf("u-bob"))
      .withHosted("Digger", true).withDirect("Digger", true)
    val view = newSessionView(t, form, overview, administrator = true, ready = true)
    val digger = view.slots[1]
    assertTrue(digger.hosted && digger.open)
    assertEquals(true, digger.direct)
    assertTrue(digger.chips.isEmpty())
    assertEquals(listOf(s.hostedLine, s.openHostedLine), digger.notes)
    assertNull(newSessionView(t, form, overview, administrator = false, ready = true).slots[1].direct)
    val plan = request(form).worlds[1]
    assertTrue(plan.hosted && plan.direct && plan.open)
    assertTrue(plan.userIds.isEmpty())
    // Open no more, hosted for the players named
    val closed = form.withOpen("Digger", false).withUsers("Digger", listOf("u-bob"))
    val closedNotes = newSessionView(t, closed, overview, true, true).slots[1].notes
    assertEquals(listOf(s.hostedLine, s.hostedPlayersLine), closedNotes)
    val unhosted = form.withHosted("Digger", false)
    assertFalse("Digger" in unhosted.direct || "Digger" in unhosted.openToAll)
  }

  @Test
  fun `locks, the bar of open slots, a switch the others settle and SyncLocks`() {
    val form = filled().withLocks(true)
    val view = newSessionView(t, form, overview, administrator = false, ready = true)
    // Three left to chance: 1 to 2 start open, about half shown
    val bar = assertNotNull(view.bar)
    assertEquals(1 to 2, bar.first to bar.last)
    assertEquals(1, bar.value)
    assertTrue(bar.slider)
    assertEquals(s.openOf(1, 3), bar.text)
    assertNotNull(view.byChance)
    assertEquals(listOf("pointHints", "autoHints", "earlyKeys", "cheatHints"), view.checks.map { it.key })
    assertEquals(listOf("keysMin", "keysMax", "locksProgressionBalancing"), view.lockNumbers.map { it.key })
    assertTrue(view.usesLocks)
    assertEquals(LockSwitchView(LockChoice.RANDOM, lockAllowed = true), view.slots[0].lock)
    val sent = request(form.withOpenCount(2))
    assertEquals(2, sent.options.openSlots)
    assertTrue(sent.worlds.all { it.random && !it.locked })
    // Two open: the third left to chance has to be locked
    val settled = form.withChoice("Alice", LockChoice.OPEN).withChoice("Bob", LockChoice.OPEN)
    val settledView = newSessionView(t, settled, overview, false, true)
    assertEquals(LockChoice.LOCKED, settledView.slots[2].lock?.choice)
    assertTrue(request(settled).worlds[2].locked)
    assertNotNull(settledView.slots[2].keyChoices)
    // A SyncLock of two: locked, no switch; alone it stops the form
    val synced = form.withSync("Alice", 1).withSync("Bob", 1)
    val syncedView = newSessionView(t, synced, overview, false, true)
    assertNull(syncedView.slots[0].lock)
    assertEquals(1, syncedView.slots[0].sync)
    assertEquals(listOf(1), request(synced).worlds.take(2).map { it.syncLock }.distinct())
    val alone = form.withSync("Alice", 1)
    val aloneView = newSessionView(t, alone, overview, false, true)
    assertEquals(listOf(s.syncLockAlone(1)), aloneView.lonely)
    assertFalse(aloneView.canGenerate)
    // Numbers closed up
    val moved = synced.withSync("Alice", null).withSync("Bob-2", 2).withSync("Bob", 2)
    assertEquals(mapOf("Bob" to 1, "Bob-2" to 1), moved.sync)
    // A slot's own keys
    val keys = settled.withKeys("Bob-2", KeyRange(1, 3))
    assertEquals(KeyRange(1, 3), request(keys).worlds[2].keys)
    // Locks off: no locks sent, early keys and the chance off
    val off = form.withCheck("earlyKeys", true).withCheck("openByChance", true).withLocks(false)
    val plain = request(off)
    assertNull(plain.options.openSlots)
    assertFalse(plain.options.earlyKeys || plain.options.openByChance)
    assertTrue(plain.worlds.none { it.random || it.locked })
  }

  @Test
  fun `the options' numbers stay within what they may be, and the plando's modules switch`() {
    val form = filled()
    assertEquals(16, form.withNumber("keysMin", 40).options.keysMin)
    assertEquals(3, form.withNumber("keysMin", 3).options.keysMax)
    assertEquals(3, form.withNumber("keysMin", 3).withNumber("keysMax", 1).options.keysMax)
    assertEquals(99, form.withNumber("locksProgressionBalancing", 120).options.locksProgressionBalancing)
    assertEquals(25, form.withNumber("hintCost", 25).options.hintCost)
    assertEquals("goal", form.withSelect("releaseMode", "goal").options.releaseMode)
    assertEquals("minimal", form.withSelect("locksAccessibility", "minimal").options.locksAccessibility)
    val items = form.withCheck("plando:items", true).withCheck("plando:texts", false)
    assertEquals(setOf(PlandoModule.BOSSES, PlandoModule.CONNECTIONS, PlandoModule.ITEMS), items.options.plando)
    val hints = form.withCheck("pointHints", true)
    val numbers = newSessionView(t, hints, overview, false, true).hintNumbers
    assertEquals(listOf("hintCost", "locationCheckPoints"), numbers.map { it.key })
    assertEquals("0.6.3", request(form.withVersion("0.6.3")).apVersion)
  }

  @Test
  fun `a seed from elsewhere has its slots and release, no locks, nothing generated`() {
    val slots = listOf(SeedSlot("Alice", "Hollow Knight"), SeedSlot("Bob", "Celeste"))
    val info = SeedInfo("seed-token", "12345", "0.6.3", "0.6.1", slots)
    val form = newSessionForm(overview).seedChecking().withSeed(info, "AP_12345.zip")
      .withUsers("Alice", listOf("u-alice")).withUsers("Bob", listOf("u-bob")).withLocks(true)
    val view = newSessionView(t, form, overview, administrator = true, ready = true)
    assertEquals(s.stepSeed, view.step)
    assertFalse(view.addYamls || view.useSeed || view.clearAll)
    val seed = assertNotNull(view.seed)
    assertEquals(s.seedFound("12345", "0.6.1", 2, 0), seed.found)
    assertEquals(s.seedNoSpoiler, seed.noSpoiler)
    assertNull(view.locks)
    assertNull(view.versions)
    assertEquals(s.archipelagoVersion("0.6.3"), view.versionLabel)
    assertTrue(view.plando.isEmpty() && view.generation.isEmpty())
    assertEquals(s.startWithSeed, view.generate)
    val sent = request(form)
    assertEquals("seed-token", sent.seed)
    assertTrue(sent.yamls.isEmpty())
    assertEquals("0.6.3", sent.apVersion)
    assertTrue(form.withoutSeed().worlds.isEmpty())
    val refused = form.withSeedRefused("Bad zip", "not a seed")
    assertEquals(listOf("Bad zip: not a seed"), refused.problems.map { it.message })
    assertTrue(newSessionView(t, newSessionForm(overview), overview, administrator = true, ready = true).useSeed)
    assertEquals("/api/sessions/new/seed/seed-token", seedPath("seed-token"))
  }

  @Test
  fun `the generation shows its steps, how long it runs and whether it works`() {
    val start = 1_000_000L
    val view = generationView(t, GenerationProgress(GenerationStage.FILLING, 40, cpu = 98), start, null, start + 65_000)
    assertEquals(listOf(StepState.DONE, StepState.CURRENT, StepState.TODO, StepState.TODO), view.steps.map { it.state })
    assertEquals("1. ${s.generationStep(GenerationStep.CHECK)}", view.steps[0].text)
    assertEquals("${s.generationStage(GenerationStage.FILLING)} 40 %", view.line)
    assertEquals(0.4, view.fraction)
    assertEquals(s.generationTime("1:05"), view.time)
    assertEquals(s.generationWorkingCpu(98) to "ok", view.pill to view.pillColor)
    val waiting = generationView(t, GenerationProgress(GenerationStage.WAITING, 2), null, null, start)
    assertEquals(s.generationWaitingTurn to "muted", waiting.pill to waiting.pillColor)
    assertNull(waiting.time)
    val still = GenerationProgress(GenerationStage.PLAYTHROUGH, 90, cpu = 1)
    val quiet = generationView(t, still, start, start, start + 125_000)
    assertEquals(s.generationQuiet(2) to "trap", quiet.pill to quiet.pillColor)
    assertEquals(s.generationWorking, generationView(t, null, null, null, start).pill)
    assertEquals("1:02:03", generationClock(3_723_000))
    assertEquals(5L, quietSince(GenerationProgress(GenerationStage.FILLING, 1, cpu = 2), null, 5))
    assertEquals(3L, quietSince(GenerationProgress(GenerationStage.FILLING, 1, cpu = 2), 3, 5))
    assertNull(quietSince(GenerationProgress(GenerationStage.FILLING, 1, cpu = 50), 3, 5))
    assertTrue(generationAccent("[gateway] started") && generationAccent("$ python Generate.py"))
    assertFalse(generationAccent("Filling the multiworld"))
    assertEquals(listOf(s.sessionCreated, s.startLocked("Bob, Bob-2")), createdLines(t, listOf("Bob", "Bob-2")))
    assertEquals("/api/sessions/new/creation/friday-chaos/log?since=12", creationLogPath("friday-chaos", 12))
  }
}
