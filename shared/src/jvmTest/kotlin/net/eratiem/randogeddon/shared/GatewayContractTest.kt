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
