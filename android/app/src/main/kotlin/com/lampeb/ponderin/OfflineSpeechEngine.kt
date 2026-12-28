package com.lampeb.ponderin

/** The engines of the phone that can listen without sending the voice. */
internal enum class OfflineSpeechEngine { BUILT_IN, GOOGLE }

/** Whether an engine that gave this list has [locale]; false without a list. */
internal fun List<String>?.has(locale: String): Boolean =
    this?.any { it.equals(locale, ignoreCase = true) } == true

/**
 * Picks the engine that really has [locale]. Each engine keeps its own
 * languages: Korean added to Google voice typing is unknown to the engine
 * built into Android (Galaxy S22, 27 December 2026).
 *
 * A list is null when the engine did not say what it has. Google's engine then
 * stays out: it may go online for a language it does not have. The built-in one
 * never does, so it may still try, and refuses a missing language itself.
 */
internal fun chooseOfflineSpeechEngine(
    locale: String,
    builtInAvailable: Boolean,
    builtInLanguages: List<String>?,
    googleLanguages: List<String>?,
): OfflineSpeechEngine? = when {
    builtInAvailable && builtInLanguages.has(locale) -> OfflineSpeechEngine.BUILT_IN
    googleLanguages.has(locale) -> OfflineSpeechEngine.GOOGLE
    builtInAvailable -> OfflineSpeechEngine.BUILT_IN
    else -> null
}
