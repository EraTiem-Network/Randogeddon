import org.jetbrains.kotlin.gradle.targets.js.dsl.KotlinJsBinaryMode
import org.jetbrains.kotlin.gradle.targets.js.ir.KotlinJsIrTarget
import org.jetbrains.kotlin.gradle.targets.js.ir.Library

plugins {
  alias(libs.plugins.kotlin.multiplatform)
}

/**
 * `shared` for the new web app (`web/`, SvelteKit): a JavaScript library (ES module and TypeScript declarations) of
 * the texts, themes and layout logic, so they stay in one place. `shared` itself carries no JavaScript annotations:
 * what the web app may call is exported here (jsMain), as plain values (codes for enums, numbers for numbers).
 *
 * `:shared-js:assembleWeb` writes `build/web/`: `lib/` (the npm package `@randogeddon/shared`), `themes.css` (every
 * theme's palettes as CSS variables), `fonts.css` and `fonts/` (the themes' fonts). The CSS is made from Themes.kt and
 * Fonts.kt by the JVM side of this module (jvmMain's `WriteCss.kt`, running commonMain's `WebCss.kt`), never by hand.
 */
kotlin {
  jvmToolchain(25)

  // Only for writing the CSS at build time (and testing it on the JVM)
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

// themes.css and fonts.css, written by the JVM side (on the Java the module is built for)
val webCss = layout.buildDirectory.dir("generated/web-css")
val cssLauncher = extensions.getByType<JavaToolchainService>().launcherFor {
  languageVersion.set(JavaLanguageVersion.of(25))
}
val writeWebCss by tasks.registering(JavaExec::class) {
  group = "build"
  description = "Writes themes.css and fonts.css from shared's Themes.kt and Fonts.kt."
  val main = kotlin.jvm().compilations.getByName("main")
  classpath(listOfNotNull(main.output.allOutputs, main.runtimeDependencyFiles))
  mainClass.set("net.eratiem.randogeddon.sharedjs.WriteCssKt")
  javaLauncher.set(cssLauncher)
  val out = webCss
  outputs.dir(out)
  argumentProviders.add(CommandLineArgumentProvider { listOf(out.get().asFile.absolutePath) })
}

// The themes' fonts, where the old web app keeps them (webApp/ is only read: the files are cut by scripts/fonts.py)
val themeFonts = rootProject.layout.projectDirectory.dir("webApp/src/wasmJsMain/resources/fonts")

val assembleWeb by tasks.registering(Sync::class) {
  group = "build"
  description = "Writes build/web/: the npm package @randogeddon/shared (lib/), themes.css, fonts.css and fonts/."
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
  from(writeWebCss)
  from(themeFonts) {
    include("*.ttf", "licences/**")
    into("fonts")
  }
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
