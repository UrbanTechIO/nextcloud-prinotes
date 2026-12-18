package com.prinotes.app

import android.os.Build
import android.view.View
import android.view.ViewGroup
import androidx.core.view.ViewCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.android.FlutterView

/**
 * Leave the app while the keyboard is open (or moving) and Android hides it while the window is away.
 * Flutter's view holds back all window-inset updates while it thinks a keyboard animation is running, and that
 * animation never reports its end, so on return the screen is laid out as if the keyboard were still open:
 * lists end halfway down, until the app is killed.
 *
 * Whenever the window is back, the hold-back is removed (the view then takes every update as it comes) and
 * the current insets are requested again.
 */
open class InsetsRefreshActivity : FlutterFragmentActivity() {
    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) refreshInsets()
    }

    override fun onResume() {
        super.onResume()
        refreshInsets()
    }

    private fun findFlutterView(view: View): FlutterView? {
        if (view is FlutterView) return view
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) findFlutterView(view.getChildAt(i))?.let { return it }
        }
        return null
    }

    private fun refreshInsets() {
        val decor = window.decorView
        decor.post {
            try {
                findFlutterView(decor)?.let { flutterView ->
                    flutterView.setOnApplyWindowInsetsListener(null)
                    if (Build.VERSION.SDK_INT >= 30) flutterView.setWindowInsetsAnimationCallback(null)
                }
            } catch (_: Throwable) {
                // never let this break the app: worst case the old behaviour stays
            }
            ViewCompat.requestApplyInsets(decor)
        }
    }
}
