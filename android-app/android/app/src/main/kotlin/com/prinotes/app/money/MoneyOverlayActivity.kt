package com.prinotes.app.money

import com.prinotes.app.AiChannel
import com.prinotes.app.SpeechChannel
import io.flutter.embedding.android.FlutterActivityLaunchConfigs.BackgroundMode
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * The Money widget's mic and + open this see-through window over the home screen. It runs a tiny Flutter app
 * (moneyOverlayMain) that only listens or asks for a line and saves it, so PriNotes itself does not open and
 * no PIN is asked. It stays in front only while in use, which the phone's AI requires.
 */
class MoneyOverlayActivity : FlutterFragmentActivity() {
    override fun getDartEntrypointFunctionName(): String = "moneyOverlayMain"

    override fun getDartEntrypointArgs(): List<String> = listOf(
        intent.getStringExtra("kind").orEmpty(),
        intent.getIntExtra("note", 0).toString(),
        intent.getStringExtra("block").orEmpty(),
    )

    override fun getBackgroundMode(): BackgroundMode = BackgroundMode.transparent

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AiChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        SpeechChannel(this, flutterEngine.dartExecutor.binaryMessenger)
    }
}
