package com.lampeb.ponderin

import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.speech.RecognitionListener
import android.speech.RecognitionService
import android.speech.RecognitionSupport
import android.speech.RecognitionSupportCallback
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import android.util.Log
import androidx.annotation.RequiresApi

/** One native microphone-owning recognition session. All calls are on the main looper. */
internal class SystemSpeechCapture(
    private val context: Context,
    private val emit: (String, Map<String, Any>) -> Unit,
) {
    private class Session(val id: Int, val recognizer: SpeechRecognizer) {
        var releasing = false
        var terminal = false
        var destroying = false
    }

    private val main = Handler(Looper.getMainLooper())
    private var active: Session? = null

    /**
     * The locales an engine said it has ([prepareOnDevice]), with the very
     * Google service that said so, or null for the built-in engine.
     */
    private val offlineEngines = mutableMapOf<String, ComponentName?>()

    /** The locales Google's engine said it does not have. */
    private val missingFromGoogle = mutableSetOf<String>()

    /** Whether adding [locale] to Google voice typing would let it listen. */
    fun canAddLanguage(locale: String?): Boolean = locale != null && locale in missingFromGoogle

    /** Android's own on-device engine. It never uses the network. */
    private fun hasBuiltInEngine(): Boolean =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.S &&
            SpeechRecognizer.isOnDeviceRecognitionAvailable(context)

    /**
     * Finds the engine that can listen to [locale] without the network, then
     * tells [onReady] whether there is one. Always answers, within [CHECK_LIMIT_MS].
     */
    fun prepareOnDevice(locale: String?, onReady: (Boolean) -> Unit) {
        val builtIn = hasBuiltInEngine()
        // Before Android 13 an engine cannot say which languages it has.
        if (locale == null || Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
            onReady(builtIn)
            return
        }
        if (locale in offlineEngines) {
            onReady(true)
            return
        }
        val asked = SystemClock.uptimeMillis()
        fun settle(
            builtInLanguages: List<String>?,
            googleLanguages: List<String>?,
            service: ComponentName? = null,
        ) {
            val engine = chooseOfflineSpeechEngine(locale, builtIn, builtInLanguages, googleLanguages)
            Log.i(TAG, "offline engine for $locale: $engine")
            // The built-in engine tried without proof is not remembered: a
            // slow check must not hide Google's engine from the next one.
            val proven = builtInLanguages.has(locale) || googleLanguages.has(locale)
            if (engine != null && proven) {
                offlineEngines[locale] = service.takeIf { engine == OfflineSpeechEngine.GOOGLE }
            }
            if (googleLanguages != null && !proven) missingFromGoogle += locale
            else missingFromGoogle -= locale
            onReady(engine != null)
        }
        fun askGoogle(builtInLanguages: List<String>?) {
            val service = findGoogleEngine()
            if (service == null) settle(builtInLanguages, null)
            else installedLanguages(
                locale,
                asked + CHECK_LIMIT_MS,
                { SpeechRecognizer.createSpeechRecognizer(context, service) },
            ) { settle(builtInLanguages, it, service) }
        }
        if (!builtIn) {
            askGoogle(null)
            return
        }
        installedLanguages(
            locale,
            asked + BUILT_IN_LIMIT_MS,
            { SpeechRecognizer.createOnDeviceSpeechRecognizer(context) },
        ) {
            if (it.has(locale)) settle(it, null)
            else askGoogle(it)
        }
    }

    /** Google's speech service (voice typing), where the learner adds languages. */
    private fun findGoogleEngine(): ComponentName? =
        context.packageManager.queryIntentServices(
            Intent(RecognitionService.SERVICE_INTERFACE).setPackage(GOOGLE_SPEECH), 0,
        ).firstOrNull()?.serviceInfo?.let { ComponentName(it.packageName, it.name) }

    /** Answers exactly once, with null when the engine has not said by [deadline]. */
    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun installedLanguages(
        locale: String,
        deadline: Long,
        create: () -> SpeechRecognizer,
        onAnswer: (List<String>?) -> Unit,
    ) {
        val recognizer = try {
            create()
        } catch (error: Exception) {
            Log.w(TAG, "Engine unavailable", error)
            onAnswer(null)
            return
        }
        var answered = false
        fun answer(languages: List<String>?) {
            if (answered) return
            answered = true
            try {
                recognizer.destroy()
            } catch (error: Exception) {
                Log.w(TAG, "Language check cleanup failed", error)
            }
            onAnswer(languages)
        }
        main.postAtTime({ answer(null) }, deadline)
        try {
            recognizer.checkRecognitionSupport(
                recognitionIntent(locale),
                context.mainExecutor,
                object : RecognitionSupportCallback {
                    override fun onSupportResult(support: RecognitionSupport) =
                        answer(support.installedOnDeviceLanguages)
                    // Google's service reports an error (14) just before its
                    // real answer: leave that answer a moment to come.
                    override fun onError(error: Int) {
                        main.postDelayed({ answer(null) }, LATE_ANSWER_MS)
                    }
                },
            )
        } catch (error: Exception) {
            Log.w(TAG, "Language check failed", error)
            answer(null)
        }
    }

    private fun recognitionIntent(locale: String) =
        Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
        }

    fun start(id: Int, locale: String, onDevice: Boolean): Boolean {
        if (active != null || !SpeechRecognizer.isRecognitionAvailable(context)) return false
        val google = if (onDevice) offlineEngines[locale] else null
        val recognizer = if (google != null) {
            SpeechRecognizer.createSpeechRecognizer(context, google)
        } else if (onDevice) {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S || !hasBuiltInEngine()) return false
            SpeechRecognizer.createOnDeviceSpeechRecognizer(context)
        } else {
            SpeechRecognizer.createSpeechRecognizer(context)
        }
        val session = Session(id, recognizer)
        active = session
        fun event(method: String, payload: Map<String, Any>) {
            if (active === session && !session.releasing) {
                emit(method, payload + ("session" to id))
            }
        }
        fun transcript(bundle: Bundle?, isFinal: Boolean) {
            val words = bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)
                ?.filter { it.isNotBlank() }.orEmpty()
            if (words.isEmpty()) return
            val scores = bundle?.getFloatArray(SpeechRecognizer.CONFIDENCE_SCORES)
            val alternatives = words.mapIndexed { index, word ->
                mapOf("words" to word, "confidence" to (scores?.getOrNull(index)?.toDouble() ?: -1.0))
            }
            event("result", mapOf("alternates" to alternatives, "isFinal" to isFinal))
        }
        recognizer.setRecognitionListener(object : RecognitionListener {
            override fun onReadyForSpeech(params: Bundle?) = event("status", mapOf("status" to "listening"))
            override fun onEndOfSpeech() = event("status", mapOf("status" to "notListening"))
            override fun onResults(results: Bundle?) {
                if (!onTerminal(session)) return
                transcript(results, true)
                event("status", mapOf("status" to "done"))
            }
            override fun onPartialResults(results: Bundle?) = transcript(results, false)
            override fun onError(error: Int) {
                if (!onTerminal(session)) return
                // The language may have been removed since the check: ask again.
                if (onDevice && (error == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED ||
                        error == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE)
                ) offlineEngines.remove(locale)
                val name = when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "error_no_match"
                    else -> "error_$error"
                }
                event("error", mapOf("message" to name))
            }
            override fun onRmsChanged(rmsdB: Float) = event("level", mapOf("level" to rmsdB.toDouble()))
            override fun onBeginningOfSpeech() {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        try {
            recognizer.startListening(recognitionIntent(locale).apply {
                // Google's service goes online unless told not to. With the
                // language installed, it then listens on the phone only.
                if (google != null) putExtra(RecognizerIntent.EXTRA_PREFER_OFFLINE, true)
                putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true)
                putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 5)
            })
        } catch (error: Exception) {
            // No native start was dispatched. Keep the handle for teardown.
            session.terminal = true
            throw error
        }
        return true
    }

    /** A results/error callback closes recognition. End-of-speech alone does not. */
    private fun onTerminal(session: Session): Boolean {
        if (active !== session || session.terminal) return false
        session.terminal = true
        if (session.releasing) {
            destroyAndConfirm(session)
            return false
        }
        return true
    }

    fun stop(id: Int): Boolean {
        val session = active?.takeIf { it.id == id } ?: return false
        if (session.releasing) return true
        session.releasing = true
        try {
            if (session.terminal) destroyAndConfirm(session)
            else session.recognizer.stopListening()
        } catch (error: Exception) {
            session.releasing = false
            throw error
        }
        return true
    }

    private fun destroyAndConfirm(session: Session) {
        if (session.destroying) return
        session.destroying = true
        try {
            session.recognizer.destroy()
        } catch (error: Exception) {
            session.releasing = false
            session.destroying = false
            emit("releaseFailed", mapOf("session" to session.id))
            return
        }
        // The terminal callback has already ended recognition. The recognizer
        // may post its remaining teardown on this same main looper.
        main.post {
            if (active === session) {
                active = null
                emit("released", mapOf("session" to session.id))
            }
        }
    }

    fun dispose() {
        active?.recognizer?.destroy()
        active = null
    }

    private companion object {
        const val TAG = "SystemSpeechCapture"
        const val GOOGLE_SPEECH = "com.google.android.tts"
        // The learner waits for both checks: one limit for the two. The first
        // one starts the engine: 1.4 s on a Galaxy S22, then 0.1 s for both.
        const val BUILT_IN_LIMIT_MS = 2000L
        const val CHECK_LIMIT_MS = 3000L
        const val LATE_ANSWER_MS = 500L
    }
}
