package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.i18n.Language

/*
 * What the browser does for the texts, as the old web app asks its browser (webApp's Platform.wasmJs.kt): the time
 * and the date in the language's way. Not exported: TextsJs' `clock` and `date` call them.
 */

/** `08:17` (the 24 hours, in the browser's time zone). */
internal fun clockOf(epochMillis: Double, language: Language): String {
  val tag = language.tag
  val text: String = js(
    """new Date(epochMillis).toLocaleTimeString(tag, { hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })"""
  )
  return text
}

/** `14 Nov 2026, 08:17` (English), `14.11.2026, 08:17` (German: [Language.numericDates]). */
internal fun dateOf(epochMillis: Double, language: Language): String {
  val tag = language.tag
  val numeric = language.numericDates
  val text: String = js(
    """new Date(epochMillis).toLocaleString(tag, {
         day: numeric ? '2-digit' : 'numeric', month: numeric ? '2-digit' : 'short',
         year: 'numeric', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' })"""
  )
  return text
}
