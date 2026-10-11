package com.shravanam.shravanam

import android.content.Intent
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Retain the engine shared with background audio and expose Android's share sheet.
class MainActivity : AudioServiceActivity() {
    private var links: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        links = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.shravanam.app/links")
        links!!.setMethodCallHandler { call, result ->
            when (call.method) {
                "takeLink" -> {
                    val value = if (intent?.action == Intent.ACTION_VIEW) intent.dataString else null
                    intent?.data = null
                    result.success(value)
                }
                "share" -> {
                    val text = call.argument<String>("text")
                    if (text.isNullOrBlank()) {
                        result.error("invalid_share", "Missing share text", null)
                    } else {
                        try {
                            startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).apply {
                                type = "text/plain"
                                putExtra(Intent.EXTRA_TEXT, text)
                            }, "Share lecture"))
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("share_failed", "Unable to open the share sheet", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        // The intent remains available until Dart consumes it, including startup.
        links?.invokeMethod("linkAvailable", null)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        links?.setMethodCallHandler(null)
        links = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
