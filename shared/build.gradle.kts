plugins {
  alias(libs.plugins.kotlin.multiplatform)
  alias(libs.plugins.kotlin.serialization)
}

/**
 * The project's version as a constant (`RandogeddonVersion.VERSION`), so the tracker, the gateway and the web app
 * each know which build they are (the panel shows them).
 */
val generatedVersion = layout.buildDirectory.dir("generated/version/commonMain/kotlin")
val writeVersion by tasks.registering {
  val version = project.version.toString()
  val out = generatedVersion
  inputs.property("version", version)
  outputs.dir(out)
  doLast {
    val file = out.get().file("net/eratiem/randogeddon/shared/RandogeddonVersion.kt").asFile
    file.parentFile.mkdirs()
    file.writeText(
      """
      |package net.eratiem.randogeddon.shared
      |
      |/** This build's version (root build.gradle.kts), written by the build. */
      |object RandogeddonVersion {
      |  const val VERSION = "$version"
      |}
      |""".trimMargin()
    )
  }
}
tasks.matching { it.name.startsWith("compileKotlin") || it.name.endsWith("SourcesJar") }.configureEach { dependsOn(writeVersion) }

/**
 * The API contract between the tracker server and the web app. Kept free of JVM-only libraries, so native Android or
 * iOS targets can be added later. Also built for JavaScript: `shared-js` makes the new web app's library of it.
 */
kotlin {
  jvmToolchain(25)

  jvm()
  js(IR) {
    // The tests in Node (no browser needed); the browser is where the library runs
    browser { testTask { enabled = false } }
    nodejs()
  }

  sourceSets {
    commonMain {
      kotlin.srcDir(generatedVersion)
      dependencies {
        api(libs.kotlinx.serialization.json)
      }
    }
    // The tests of the common code run on the JVM and in Node; the texts' checks (every language complete, no value
    // dropped), the fonts' files, the signing key and the two large layout tests (they read files) stay in jvmTest
    commonTest.dependencies {
      implementation(kotlin("test"))
    }
  }
}

// GatewayContractTest and TrackerContractTest read the JSON samples the Elixir tests read too (contract/gateway/,
// contract/tracker/): a changed sample runs them again
tasks.named<Test>("jvmTest") {
  inputs.dir(rootProject.layout.projectDirectory.dir("contract/gateway"))
    .withPropertyName("gatewayContract").withPathSensitivity(PathSensitivity.RELATIVE)
  inputs.dir(rootProject.layout.projectDirectory.dir("contract/tracker"))
    .withPropertyName("trackerContract").withPathSensitivity(PathSensitivity.RELATIVE)
}
