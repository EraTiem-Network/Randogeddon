package net.eratiem.randogeddon.sharedjs

import java.io.File

/** Writes `themes.css` and `fonts.css` into the folder in [args] (`:shared-js:writeWebCss`). */
fun main(args: Array<String>) {
  val out = File(requireNotNull(args.singleOrNull()) { "Usage: WriteCss <folder>" })
  out.mkdirs()
  out.resolve("themes.css").writeText(themesCss())
  out.resolve("fonts.css").writeText(fontsCss())
}
