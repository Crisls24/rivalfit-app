package com.rivalfit.rivalfit

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Speaks the training advice with the phone's own Spanish voice. Other audio is
 * only turned down while a sentence plays. All state lives on the main thread.
 */
class TrainingVoice(private val context: Context) {
    private class Utterance(val id: String, val text: String, val result: MethodChannel.Result)

    private val main = Handler(Looper.getMainLooper())
    private val audio = context.getSystemService(AudioManager::class.java)
    private val focusListener = AudioManager.OnAudioFocusChangeListener { }
    private var engine: TextToSpeech? = null
    private var ready = false
    private var current: Utterance? = null
    private var count = 0

    /** Answers true when the sentence ends, or false without a Spanish voice. */
    fun speak(text: String, result: MethodChannel.Result) {
        finish(true)
        val utterance = Utterance("training-${++count}", text, result)
        current = utterance
        if (engine == null) {
            // The callback may arrive before the constructor returns.
            engine = TextToSpeech(context.applicationContext) { status ->
                main.post { onReady(status) }
            }
        } else if (ready) {
            play(utterance)
        }
    }

    fun stop() {
        finish(true)
        if (ready) engine?.stop()
    }

    fun release() {
        finish(true)
        close()
    }

    private fun onReady(status: Int) {
        val tts = engine ?: return
        if (status != TextToSpeech.SUCCESS || !useSpanish(tts)) {
            close()
            finish(false)
            return
        }
        tts.setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                .build()
        )
        tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) = Unit
            override fun onDone(id: String) = ended(id)
            override fun onStop(id: String, interrupted: Boolean) = ended(id)
            override fun onError(id: String, code: Int) = ended(id)
            @Deprecated("Required by the base class")
            override fun onError(id: String) = ended(id)
        })
        ready = true
        current?.let(::play)
    }

    /** The phone's own Spanish first, then the most common regional voices. */
    private fun useSpanish(tts: TextToSpeech): Boolean {
        val device = Locale.getDefault()
        val regional = listOfNotNull(
            device.takeIf { it.language == "es" },
            Locale("es", "MX"),
            Locale("es", "US"),
            Locale("es", "ES"),
        )
        val exact = regional.firstOrNull {
            tts.isLanguageAvailable(it) >= TextToSpeech.LANG_COUNTRY_AVAILABLE
        }
        return tts.setLanguage(exact ?: Locale("es")) >= TextToSpeech.LANG_AVAILABLE
    }

    @Suppress("DEPRECATION") // The replacement needs Android 8; the app supports 7.
    private fun play(utterance: Utterance) {
        audio?.requestAudioFocus(
            focusListener,
            AudioManager.STREAM_MUSIC,
            AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK,
        )
        val queued = engine?.speak(utterance.text, TextToSpeech.QUEUE_FLUSH, null, utterance.id)
        if (queued != TextToSpeech.SUCCESS) finish(true)
    }

    private fun ended(id: String) {
        main.post { if (current?.id == id) finish(true) }
    }

    @Suppress("DEPRECATION")
    private fun finish(available: Boolean) {
        val utterance = current ?: return
        current = null
        audio?.abandonAudioFocus(focusListener)
        utterance.result.success(available)
    }

    private fun close() {
        ready = false
        engine?.shutdown()
        engine = null
    }
}
