package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.Theme
import net.eratiem.randogeddon.shared.ThemeColors
import net.eratiem.randogeddon.shared.fontOf
import net.eratiem.randogeddon.shared.palettes

/**
 * The font the default theme draws with, and every other theme's after its own: the face the old web app (Compose
 * for Web) drew with by itself (Roboto Regular 2.137, the one font skiko.wasm carried; bold is made of it). The
 * web app ships that very file (`web/`), so its family name is the one here.
 */
const val ORIGINAL_FONT_FAMILY = "Roboto"

/** The page's mode in the CSS (`data-mode`): automatic is resolved in the page, by `prefers-color-scheme`. */
val CSS_MODES = listOf("light", "dark")

/** A theme as the page names it (`data-theme`, `ap-theme`): its code, as the old web app stored it. */
val Theme.cssId: String get() = code

/** `panelAlt` -> `--c-panel-alt`. */
fun cssVariable(property: String): String =
  "--c-" + property.replace(Regex("([a-z0-9])([A-Z])"), "$1-$2").lowercase()

/** An ARGB number as `#rrggbb`, or `#rrggbbaa` when it is see-through. */
fun cssColour(argb: Long): String {
  val rgb = (argb and 0xFFFFFF).toString(16).padStart(6, '0')
  val alpha = (argb shr 24) and 0xFF
  return if (alpha == 0xFFL) "#$rgb" else "#$rgb${alpha.toString(16).padStart(2, '0')}"
}

/**
 * Every colour of [palette] by its CSS variable, in the order [ThemeColors] has them; the [ThemeColors.hues] as
 * `--c-hue-0` … `--c-hue-7`. A new colour in ThemeColors goes here too (the JVM test finds one that doesn't).
 */
fun cssColours(palette: ThemeColors): List<Pair<String, String>> = listOf(
  "background" to palette.background,
  "panel" to palette.panel,
  "panelAlt" to palette.panelAlt,
  "border" to palette.border,
  "text" to palette.text,
  "muted" to palette.muted,
  "brandStart" to palette.brandStart,
  "brandEnd" to palette.brandEnd,
  "onBrand" to palette.onBrand,
  "progression" to palette.progression,
  "useful" to palette.useful,
  "trap" to palette.trap,
  "ok" to palette.ok,
  "warn" to palette.warn,
  "key" to palette.key,
  "locked" to palette.locked,
  "barBackground" to palette.barBackground,
  "shadow" to palette.shadow,
  "liveDot" to palette.liveDot,
  "offlineDot" to palette.offlineDot,
).map { (name, argb) -> cssVariable(name) to cssColour(argb) } +
  palette.hues.mapIndexed { i, argb -> "--c-hue-$i" to cssColour(argb) }

/** A CSS family name in quotes. */
private fun quoted(family: String) = "\"" + family.replace("\\", "\\\\").replace("\"", "\\\"") + "\""

/** [theme]'s font with what stands in while it loads: the original, then the browser's own. */
fun cssFontStack(theme: Theme): String {
  val family = fontOf(theme)?.family
  return listOfNotNull(family?.let(::quoted), quoted(ORIGINAL_FONT_FAMILY), "sans-serif").joinToString(", ")
}

/** `0.75`, `1` (the same on the JVM and in JavaScript). */
private fun cssNumber(value: Float): String = value.toString().removeSuffix(".0")

/**
 * `themes.css`: per theme its font (`--font-theme`, and `--font-theme-scale`: how large it is drawn against the
 * original), and per theme and mode its colours, on `:root[data-theme][data-mode]`.
 */
fun themesCss(): String = buildString {
  append("/* Every theme's colours and font, made of shared's Themes.kt and Fonts.kt by :shared-js:assembleWeb. */\n")
  for (theme in Theme.entries) {
    val id = theme.cssId
    append("\n:root[data-theme=\"$id\"] {\n")
    append("  --font-theme: ${cssFontStack(theme)};\n")
    append("  --font-theme-scale: ${cssNumber(fontOf(theme)?.scale ?: 1f)};\n")
    append("}\n")
    val (light, dark) = palettes(theme)
    for ((mode, palette) in listOf(CSS_MODES[0] to light, CSS_MODES[1] to dark)) {
      append(":root[data-theme=\"$id\"][data-mode=\"$mode\"] {\n")
      append("  color-scheme: $mode;\n")
      for ((name, colour) in cssColours(palette)) append("  $name: $colour;\n")
      append("}\n")
    }
  }
}

/**
 * `fonts.css`: the `@font-face` of every theme that brings a font (regular, and bold if it has one of its own; the
 * browser makes the bold of the others, as Compose did). The default theme's font is the web app's own.
 */
fun fontsCss(): String = buildString {
  append("/* The themes' fonts, made of shared's Fonts.kt by :shared-js:assembleWeb. */\n")
  for (theme in Theme.entries) {
    val font = fontOf(theme) ?: continue
    for ((file, weight) in listOfNotNull(font.regularFile to 400, font.boldFile?.let { it to 700 })) {
      append("\n@font-face {\n")
      append("  font-family: ${quoted(font.family)};\n")
      append("  src: url(\"$file\") format(\"truetype\");\n")
      append("  font-weight: $weight;\n")
      append("  font-style: normal;\n")
      append("  font-display: swap;\n")
      append("}\n")
    }
  }
}
