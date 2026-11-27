package com.clementine.family.clementine

import android.content.Context
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges Android-only features to Flutter (channel "clementine/bridge"):
 *  - app-icon shortcuts and widget buttons (extra "clementine_action")
 *  - text shared from other apps (recipe links)
 *  - home-screen widget data
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null
    private var pendingShare: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        readIntent(intent)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "clementine/bridge")
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "initial" -> {
                    result.success(mapOf("action" to pendingAction, "share" to pendingShare))
                    pendingAction = null
                    pendingShare = null
                }
                "updateWidget" -> {
                    getSharedPreferences(TodayWidget.PREFS, Context.MODE_PRIVATE)
                        .edit()
                        .putString("data", call.arguments as? String)
                        .apply()
                    TodayWidget.refreshAll(this)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        channel = ch
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        readIntent(intent)
        val ch = channel ?: return
        pendingAction?.let { ch.invokeMethod("action", it); pendingAction = null }
        pendingShare?.let { ch.invokeMethod("share", it); pendingShare = null }
    }

    private fun readIntent(i: Intent?) {
        if (i == null) return
        i.getStringExtra(TodayWidget.EXTRA_ACTION)?.let { pendingAction = it }
        if (i.action == Intent.ACTION_SEND && i.type?.startsWith("text/") == true) {
            pendingShare = i.getStringExtra(Intent.EXTRA_TEXT)
        }
    }
}
