rootProject.name = "Randogeddon"

pluginManagement {
  // A Maven repository that mirrors Maven Central, the Gradle plugin portal and Google, if there is one: its URL in the
  // Gradle property `randogeddon.maven` (e.g. in ~/.gradle/gradle.properties) or in RANDOGEDDON_MAVEN, its login from
  // a Gradle init script, which may find it by its name (`randogeddon.maven.name`, RANDOGEDDON_MAVEN_NAME; default
  // `mirror`); without one, those three directly
  val mirror = providers.gradleProperty("randogeddon.maven").orElse(providers.environmentVariable("RANDOGEDDON_MAVEN"))
    .orNull?.takeIf { it.isNotBlank() }
  val mirrorName = providers.gradleProperty("randogeddon.maven.name")
    .orElse(providers.environmentVariable("RANDOGEDDON_MAVEN_NAME")).orNull?.takeIf { it.isNotBlank() } ?: "mirror"
  repositories {
    if (mirror != null) {
      maven {
        name = mirrorName
        url = uri(mirror)
      }
    } else {
      repositories {
        maven {
          name = "bit-build-public"
          url = uri("https://pkg.bit-build.de/maven/public")
        }
      }
      // Only for what Google publishes (androidx, com.google, com.android), as in build.gradle.kts
//      google { content { includeGroupByRegex("""androidx\..*|com\.google\..*|com\.android\..*""") } }
    }
  }
}

include(":shared")
include(":shared-js")
include(":database")
include(":server")
include(":gateway")
// webApp/ (the old web app, Compose on Kotlin/Wasm) is kept as an archive since 0.25.10, no part of the build
