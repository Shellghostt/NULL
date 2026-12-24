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
import android.app.Activity
import android.content.Intent
import android.net.Uri
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

private class WipingDocumentBuffer : ByteArrayOutputStream() {
    fun wipe() { buf.fill(0); reset() }
}

class MainActivity : FlutterActivity() {
    private var securityChannel: MethodChannel? = null
    private var documentChannel: MethodChannel? = null
    private var documentResult: MethodChannel.Result? = null
    private var exportBytes: ByteArray? = null
    private val selectedDocuments = mutableSetOf<String>()
    private val documentExecutor = Executors.newSingleThreadExecutor()

    override fun onCreate(savedInstanceState: Bundle?) {
        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        documentChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "null/vault_documents")
        documentChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "pickDocument", "saveBackup" -> {
                    if (documentResult != null) {
                        result.error("document_busy", "Finish the current document action.", null)
                    } else {
                        try {
                            val saving = call.method == "saveBackup"
                            val bytes = if (saving) call.argument<ByteArray>("bytes") else null
                            val fileName = call.argument<String>("name") ?: "NULL-backup.nullbackup"
                            if (saving && !Regex("[a-zA-Z0-9_-]{1,80}\\.nullbackup").matches(fileName)) {
                                result.error("document_name", "Choose a valid backup filename.", null)
                            } else if (saving && (bytes == null || bytes.size > 64 * 1024 * 1024)) {
                                result.error("document_size", "Backup is too large.", null)
                            } else {
                                documentResult = result
                                exportBytes = bytes
                                val intent = Intent(if (saving) Intent.ACTION_CREATE_DOCUMENT else Intent.ACTION_OPEN_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = if (saving) "application/octet-stream" else "*/*"
                                    if (saving) putExtra(Intent.EXTRA_TITLE, fileName)
                                    addFlags(if (saving) Intent.FLAG_GRANT_WRITE_URI_PERMISSION else Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivityForResult(intent, if (saving) 8032 else 8031)
                            }
                        } catch (_: Exception) {
                            documentResult = null; exportBytes?.fill(0); exportBytes = null
                            result.error("document_unavailable", "Document action could not start.", null)
                        }
                    }
                }
                "readDocument" -> {
                    val reference = call.argument<String>("uri")
                    val maximum = call.argument<Int>("maximumBytes")
                    if (reference == null || !selectedDocuments.contains(reference) || maximum == null || maximum < 1 || maximum > 64 * 1024 * 1024) {
                        result.error("document_invalid", "Select a document again.", null)
                    } else {
                        documentExecutor.execute {
                            val output = WipingDocumentBuffer()
                            try {
                                contentResolver.openInputStream(Uri.parse(reference)).use { input ->
                                    if (input == null) throw IllegalStateException()
                                    val buffer = ByteArray(8192)
                                    try {
                                        while (true) {
                                            val count = input.read(buffer)
                                            if (count < 0) break
                                            if (output.size().toLong() + count > maximum) throw IllegalStateException()
                                            output.write(buffer, 0, count)
                                        }
                                    } finally { buffer.fill(0) }
                                }
                                val data = output.toByteArray()
                                runOnUiThread { result.success(data); data.fill(0) }
                            } catch (_: Exception) {
                                runOnUiThread { result.error("document_read_failed", "Could not read this document.", null) }
                            } finally { output.wipe() }
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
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

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != 8031 && requestCode != 8032) return
        val result = documentResult ?: return
        documentResult = null
        val bytes = exportBytes
        exportBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            bytes?.fill(0)
            result.success(if (requestCode == 8032) false else null)
            return
        }
        if (requestCode == 8031) {
            if (selectedDocuments.size >= 8) selectedDocuments.clear()
            selectedDocuments.add(uri.toString())
            result.success(uri.toString())
        } else {
            documentExecutor.execute {
                try {
                    if (bytes == null) throw IllegalStateException()
                    contentResolver.openOutputStream(uri, "wt").use { output ->
                        if (output == null) throw IllegalStateException()
                        output.write(bytes); output.flush()
                    }
                    runOnUiThread { result.success(true) }
                } catch (_: Exception) {
                    runOnUiThread { result.error("document_write_failed", "Could not save this backup.", null) }
                } finally { bytes?.fill(0) }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        documentResult?.error("document_cancelled", "Select a document again.", null)
        documentResult = null
        exportBytes?.fill(0); exportBytes = null
        selectedDocuments.clear()
        documentChannel?.setMethodCallHandler(null); documentChannel = null
        documentExecutor.shutdown()
        securityChannel?.setMethodCallHandler(null)
        securityChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
