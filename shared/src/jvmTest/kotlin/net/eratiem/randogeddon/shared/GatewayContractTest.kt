package net.eratiem.randogeddon.shared

import kotlinx.serialization.KSerializer
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.builtins.serializer
import java.io.File
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The contract with the Elixir gateway (elixir/apps/gateway): each file in contract/gateway/ at the repository's root
 * is a sample of one model as [ApiJson] encodes it. Here each sample object is encoded and compared with its file, and
 * the file decoded back to it; the Elixir side reads each file into its model and writes it back
 * (elixir/apps/core/test/randogeddon/core/contract_test.exs). A model the gateway sends or takes gets its sample on both
 * sides.
 */
class GatewayContractTest {
  /** From this module's directory, as the other tests here read the repository's files. */
  private val folder = File("../contract/gateway")

  private class Sample<T>(val serializer: KSerializer<T>, val value: T)

  private val samples: Map<String, Sample<*>> = mapOf(
    "api_error.json" to Sample(ApiError.serializer(), ApiError("Not a session ID: Brave Otter")),
    "api_error_full.json" to Sample(
      ApiError.serializer(),
      ApiError("No session brave-otter", Problem.NO_SESSION, mapOf("id" to "brave-otter"), "MultiServer said: gone"),
    ),
    // GET /internal/versions: the Archipelago releases, newest first
    "versions.json" to Sample(ListSerializer(String.serializer()), listOf("0.6.10", "0.6.8", "0.6.2")),
    // POST /internal/sessions/{id}/generate and its answers
    "generate_request.json" to Sample(
      GenerateRequest.serializer(),
      GenerateRequest(
        yamls = listOf(UploadedYaml("Alice HK.yaml", "name: Alice-HK\ngame: Hollow Knight\n")),
        locked = listOf("Alice-HK"),
        earlyKeys = true,
        syncLocks = listOf(listOf("Bob", "Carol")),
        keys = KeyRange(1, 3),
        keysPerSlot = mapOf("Bob" to KeyRange(2)),
        apVersion = "0.6.8",
        games = listOf("Hollow Knight"),
        plando = setOf(PlandoModule.BOSSES, PlandoModule.ITEMS),
        skipBalancing = true,
      ),
    ),
    "generate_result.json" to Sample(
      GenerateResult.serializer(),
      GenerateResult(
        log = listOf("Traceback (most recent call last):", "Game appears as unbeatable"),
        suspects = listOf(
          Suspect("Celeste", "Archipelago 0.6.8 has no APWorld for it"),
          Suspect("Hollow Knight", "named in the error", "hk.apworld", "0.6.7"),
        ),
      ),
    ),
    "generate_result_seed.json" to Sample(
      GenerateResult.serializer(),
      GenerateResult(seedName = "12345", seedFile = "AP_12345.zip", log = listOf("Done. Enjoy. Total Time: 12.3")),
    ),
    // GET /internal/sessions/{id}/progress, a session's spoiler log in the listing, a log's lines
    "generation_progress.json" to Sample(
      GenerationProgress.serializer(),
      GenerationProgress(GenerationStage.FILLING, 40, 97),
    ),
    "spoiler_progress.json" to Sample(SpoilerProgress.serializer(), SpoilerProgress(2, running = 3, cpu = 98)),
    "log_lines.json" to Sample(
      LogLines.serializer(),
      LogLines(listOf(LogLine(41, 1766217600000, "Creating MultiWorld.")), 41),
    ),
    // POST /internal/seeds, POST /internal/sessions/{id}/seed
    "seed_upload.json" to Sample(
      SeedUpload.serializer(),
      SeedUpload("AP_12345.zip", "UEsFBgAAAAAAAAAAAAAAAAAAAAAAAA==", "0.6.8"),
    ),
    "seed_install.json" to Sample(SeedInstall.serializer(), SeedInstall("0123456789abcdef0123456789abcdef")),
    "seed_info.json" to Sample(
      SeedInfo.serializer(),
      SeedInfo(
        "0123456789abcdef0123456789abcdef", "12345", "0.6.8", "0.6.8", listOf(SeedSlot("Alice", "APQuest")),
        spoiler = true, files = 1,
      ),
    ),
  )

  @Test
  fun `every fixture has its sample and every sample its fixture`() {
    assertTrue(folder.isDirectory, "No folder ${folder.absolutePath}")
    val files = folder.listFiles { _, name -> name.endsWith(".json") }.orEmpty().map { it.name }.toSet()
    assertEquals(samples.keys, files)
  }

  @Test
  fun `each sample encodes as its fixture and the fixture decodes as the sample`() {
    for ((name, sample) in samples) compare(name, sample)
  }

  private fun <T> compare(name: String, sample: Sample<T>) {
    val text = folder.resolve(name).readText()
    assertEquals(ApiJson.parseToJsonElement(text), ApiJson.encodeToJsonElement(sample.serializer, sample.value), name)
    assertEquals(sample.value, ApiJson.decodeFromString(sample.serializer, text), name)
  }
}
