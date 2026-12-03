package com.prinotes.app

import android.content.Intent
import android.os.Bundle
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Speech to text for the Money block's Speak button ("prinotes/speech": start, stop, cancel). It uses the
 * recogniser on the phone itself when there is one, and the phone's usual recogniser otherwise. It reports
 * "partial", "final" and "failed" back to Flutter. Listens only between start and the end of the sentence.
 */
class SpeechChannel(private val activity: FragmentActivity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "prinotes/speech")
    private var recognizer: SpeechRecognizer? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    val onDevice = SpeechRecognizer.isOnDeviceRecognitionAvailable(activity)
                    if (!onDevice && !SpeechRecognizer.isRecognitionAvailable(activity)) {
                        result.error("unavailable", "no speech recogniser", null)
                    } else {
                        start(onDevice)
                        result.success(null)
                    }
                }
                "stop" -> {
                    recognizer?.stopListening()
                    result.success(null)
                }
                "cancel" -> {
                    release()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun release() {
        recognizer?.cancel()
        recognizer?.destroy()
        recognizer = null
    }

    private fun start(onDevice: Boolean) {
        release()
        val r = if (onDevice) {
            SpeechRecognizer.createOnDeviceSpeechRecognizer(activity)
        } else {
            SpeechRecognizer.createSpeechRecognizer(activity)
        }
        recognizer = r
        r.setRecognitionListener(object : RecognitionListener {
            override fun onResults(results: Bundle?) {
                if (recognizer !== r) return
                channel.invokeMethod("final", first(results))
                release()
            }

            override fun onPartialResults(partialResults: Bundle?) {
                if (recognizer !== r) return
                val text = first(partialResults)
                if (text.isNotEmpty()) channel.invokeMethod("partial", text)
            }

            override fun onError(error: Int) {
                if (recognizer !== r) return
                // The on-phone recogniser may lack the English pack: try the phone's usual one instead.
                if (onDevice &&
                    (error == SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED ||
                        error == SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE) &&
                    SpeechRecognizer.isRecognitionAvailable(activity)
                ) {
                    start(false)
                    return
                }
                val why = when (error) {
                    SpeechRecognizer.ERROR_NO_MATCH, SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "no-speech"
                    SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "no-permission"
                    else -> "error-$error"
                }
                channel.invokeMethod("failed", why)
                release()
            }

            override fun onReadyForSpeech(params: Bundle?) {}
            override fun onBeginningOfSpeech() {}
            override fun onRmsChanged(rmsdB: Float) {}
            override fun onBufferReceived(buffer: ByteArray?) {}
            override fun onEndOfSpeech() {}
            override fun onEvent(eventType: Int, params: Bundle?) {}
        })
        r.startListening(
            Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "en-US")
                .putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true),
        )
    }

    private fun first(bundle: Bundle?): String =
        bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull().orEmpty()
}
