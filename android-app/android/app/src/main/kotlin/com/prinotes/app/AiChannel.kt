package com.prinotes.app

import androidx.fragment.app.FragmentActivity
import androidx.lifecycle.lifecycleScope
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.launch

/**
 * The phone's own AI (Gemini Nano, through ML Kit's Prompt API). It runs on the phone and only while the app
 * is in front. Flutter calls it on the "prinotes/ai" channel: status, download, modelName, generate.
 */
class AiChannel(private val activity: FragmentActivity, messenger: BinaryMessenger) {
    private val model by lazy { Generation.getClient() }

    init {
        val channel = MethodChannel(messenger, "prinotes/ai")
        channel.setMethodCallHandler { call, result ->
            activity.lifecycleScope.launch {
                try {
                    when (call.method) {
                        "status" -> result.success(
                            when (model.checkStatus()) {
                                FeatureStatus.AVAILABLE -> "available"
                                FeatureStatus.DOWNLOADABLE -> "downloadable"
                                FeatureStatus.DOWNLOADING -> "downloading"
                                else -> "unavailable"
                            },
                        )
                        "download" -> {
                            var failure: String? = null
                            var total = 0L
                            // Progress goes back to Flutter as it arrives (this coroutine runs on the main thread).
                            fun report(done: Long) = channel.invokeMethod("progress", mapOf("done" to done, "total" to total))
                            model.download().collect {
                                when (it) {
                                    is DownloadStatus.DownloadStarted -> {
                                        total = it.bytesToDownload
                                        report(0L)
                                    }
                                    is DownloadStatus.DownloadProgress -> report(it.totalBytesDownloaded)
                                    is DownloadStatus.DownloadFailed ->
                                        failure = "error ${it.e.errorCode}: ${it.e.message ?: "download failed"}"
                                    else -> {}
                                }
                            }
                            if (failure == null) result.success(true) else result.error("download", failure, null)
                        }
                        "modelName" -> result.success(model.getBaseModelName())
                        "generate" -> {
                            val prompt = call.argument<String>("prompt").orEmpty()
                            // The same sentence should always read the same way: no randomness.
                            val request = generateContentRequest(TextPart(prompt)) {
                                temperature = 0.0f
                                topK = 1
                                maxOutputTokens = 120
                            }
                            val response = model.generateContent(request)
                            result.success(response.candidates.firstOrNull()?.text ?: "")
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    result.error("ai", e.message ?: e.javaClass.simpleName, null)
                }
            }
        }
    }
}
