@file:JsExport

package net.eratiem.randogeddon.sharedjs

import net.eratiem.randogeddon.shared.i18n.Language
import net.eratiem.randogeddon.shared.i18n.Texts
import net.eratiem.randogeddon.shared.i18n.texts as textsOf

/**
 * One language's texts as this library's own functions take them. The web app's texts are its own since 0.26.26
 * (`web/src/lib/shared/texts/`): it hands an object of its own in here, which has this one behind it
 * (`web/src/lib/shared.ts`), until the functions are TypeScript too.
 */
class TextsJs internal constructor(internal val texts: Texts) {
  /** `en` or `de`. */
  val language: String = texts.language.code

  /** `08:17`. */
  fun clock(epochMillis: Double): String = clockOf(epochMillis, texts.language)
  /** `14 Nov 2026, 08:17`, `14.11.2026, 08:17`. */
  fun date(epochMillis: Double): String = dateOf(epochMillis, texts.language)
}

/** The texts of [lang] (`en`, `de`; a browser's `de-AT` too); a language Randogeddon doesn't speak: English. */
fun texts(lang: String): TextsJs = (Language.of(lang) ?: Language.DEFAULT).let { language ->
  TEXTS.getOrPut(language) { TextsJs(textsOf(language)) }
}

private val TEXTS = mutableMapOf<Language, TextsJs>()
