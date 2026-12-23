package dev.shellghost.null_vault

import io.flutter.embedding.android.FlutterActivity
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Bundle
import android.os.PersistableBundle
import android.view.WindowManager
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var securityChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        securityChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "null/vault_security")
        securityChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getPrivacyStatus" -> result.success(mapOf(
                    "screenshotsBlocked" to ((window.attributes.flags and WindowManager.LayoutParams.FLAG_SECURE) != 0)
                ))
                "copySensitive" -> {
                    val text = call.argument<String>("text")
                    if (text == null || text.length > 65536) {
                        result.error("invalid_clipboard_value", "Clipboard could not be updated.", null)
                    } else {
                        try {
                            val clipboard = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                            if (text.isEmpty()) {
                                clipboard.clearPrimaryClip()
                            } else {
                                val clip = ClipData.newPlainText("NULL", text)
                                clip.description.extras = PersistableBundle().apply {
                                    putBoolean("android.content.extra.IS_SENSITIVE", true)
                                }
                                clipboard.setPrimaryClip(clip)
                            }
                            result.success(null)
                        } catch (_: Exception) {
                            result.error("clipboard_unavailable", "Clipboard could not be updated.", null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onStop() {
        securityChannel?.invokeMethod("lock", null)
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        securityChannel?.setMethodCallHandler(null)
        securityChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
