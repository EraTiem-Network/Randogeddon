import org.jetbrains.kotlin.gradle.targets.js.dsl.KotlinJsBinaryMode
import org.jetbrains.kotlin.gradle.targets.js.ir.KotlinJsIrTarget
import org.jetbrains.kotlin.gradle.targets.js.ir.Library

plugins {
  alias(libs.plugins.kotlin.multiplatform)
}

/**
 * `shared` for the new web app (`web/`, SvelteKit): a JavaScript library (ES module and TypeScript declarations) of
 * the layout logic, which moves into the web app area by area (from 0.26.26 on: the texts and themes are its own).
 * `shared` itself carries no JavaScript annotations: what the web app may call is exported here (jsMain), as plain
 * values (codes for enums, numbers for numbers).
 *
 * `:shared-js:assembleWeb` writes `build/web/`: `lib/` (the npm package `@randogeddon/shared`) and `compare/`, what
 * the web app's tests compare its TypeScript with (made by the JVM side of this module, jvmMain's `WriteCompare.kt`).
 */
kotlin {
  jvmToolchain(25)

  // Only for writing what the TypeScript is compared with (and testing the web app's fixtures on the JVM)
  jvm()
  js(IR) {
    // The file names: `randogeddon.mjs` and `randogeddon.d.mts`, beside the Kotlin modules it imports
    outputModuleName = "randogeddon"
    // The tests in Node (no browser needed); the browser is where the library runs
    browser { testTask { enabled = false } }
    nodejs()
    useEsModules()
    generateTypeScriptDefinitions()
    binaries.library()
    compilerOptions {
      optIn.add("kotlin.js.ExperimentalJsExport")
    }
  }

  sourceSets {
    commonMain.dependencies {
      implementation(project(":shared"))
    }
    commonTest.dependencies {
      implementation(kotlin("test"))
    }
  }
}

// What the web app's own TypeScript is compared with, written by the JVM side (on the Java the module is built for)
val compare = layout.buildDirectory.dir("generated/compare")
val compareLauncher = extensions.getByType<JavaToolchainService>().launcherFor {
  languageVersion.set(JavaLanguageVersion.of(25))
}
val writeCompare by tasks.registering(JavaExec::class) {
  group = "build"
  description = "Writes every text, themes.css and fonts.css as shared has them, for the web app's tests."
  val main = kotlin.jvm().compilations.getByName("main")
  classpath(listOfNotNull(main.output.allOutputs, main.runtimeDependencyFiles))
  mainClass.set("net.eratiem.randogeddon.sharedjs.WriteCompareKt")
  javaLauncher.set(compareLauncher)
  val out = compare
  outputs.dir(out)
  argumentProviders.add(CommandLineArgumentProvider { listOf(out.get().asFile.absolutePath) })
}

val assembleWeb by tasks.registering(Sync::class) {
  group = "build"
  description = "Writes build/web/: the npm package @randogeddon/shared (lib/) and what its TypeScript is compared with."
  val library = (kotlin.targets.getByName("js") as KotlinJsIrTarget).binaries.withType(Library::class.java)
    .matching { it.mode == KotlinJsBinaryMode.PRODUCTION }.single()
  val link = library.linkTask
  val mainFile = library.mainFileName
  val version = project.version.toString()
  dependsOn(link)
  inputs.property("version", version)

  from(link.flatMap { it.destinationDirectory }) {
    include("*.mjs", "*.d.mts", "*.d.ts")
    into("lib")
  }
  from(writeCompare) { into("compare") }
  val web = layout.buildDirectory.dir("web")
  into(web)

  // The package's own package.json (the one Kotlin writes names the module after the project, not as an npm scope)
  doLast {
    val lib = web.get().asFile.resolve("lib")
    val main = mainFile.get()
    val base = main.removeSuffix(".mjs")
    val types = listOf("$base.d.mts", "$base.d.ts").firstOrNull { lib.resolve(it).isFile }
      ?: throw GradleException("No TypeScript declarations for $main in $lib")
    lib.resolve("package.json").writeText(
      """
      |{
      |  "name": "@randogeddon/shared",
      |  "version": "$version",
      |  "description": "Randogeddon's texts, themes and layout logic for the web app (Kotlin, from shared/)",
      |  "private": true,
      |  "type": "module",
      |  "main": "./$main",
      |  "module": "./$main",
      |  "types": "./$types",
      |  "exports": {
      |    ".": {
      |      "types": "./$types",
      |      "import": "./$main"
      |    }
      |  }
      |}
      |""".trimMargin()
    )
  }
}
