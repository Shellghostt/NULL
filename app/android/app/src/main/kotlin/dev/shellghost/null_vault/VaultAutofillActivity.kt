package dev.shellghost.null_vault

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.service.autofill.Dataset
import android.service.autofill.FillResponse
import android.view.autofill.AutofillManager
import android.view.autofill.AutofillValue
import android.widget.RemoteViews
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import java.net.URL
import javax.net.ssl.HttpsURLConnection
import java.util.concurrent.Executors

object VaultAssetLinks {
    fun verify(host: String, packageName: String, certificate: String): Boolean {
        var connection: HttpsURLConnection? = null
        return try {
            val safeHost = VaultAppIdentity.host(host)
            connection = URL("https://$safeHost/.well-known/assetlinks.json").openConnection() as HttpsURLConnection
            connection.instanceFollowRedirects = false; connection.connectTimeout = 5000; connection.readTimeout = 5000
            connection.setRequestProperty("Accept","application/json"); connection.setRequestProperty("Cache-Control","no-store")
            if (connection.responseCode != 200) return false
            val bytes = connection.inputStream.use { input ->
                val output = java.io.ByteArrayOutputStream(); val buffer = ByteArray(4096)
                while (true) { val count = input.read(buffer); if (count < 0) break; if (output.size() + count > 65536) return false; output.write(buffer,0,count) }; output.toByteArray()
            }
            val entries = JSONArray(String(bytes,Charsets.UTF_8)); if (entries.length() > 128) return false
            (0 until entries.length()).any { index ->
                val entry = entries.getJSONObject(index); val relations = entry.optJSONArray("relation") ?: JSONArray()
                val target = entry.optJSONObject("target"); val fingerprints = target?.optJSONArray("sha256_cert_fingerprints") ?: JSONArray()
                target?.optString("namespace") == "android_app" && target.optString("package_name") == packageName &&
                    (0 until relations.length()).any { relations.optString(it) == "delegate_permission/common.get_login_creds" } &&
                    (0 until fingerprints.length()).any { fingerprints.optString(it).replace(":","").lowercase(java.util.Locale.ROOT) == certificate }
            }
        } catch (_: Exception) { false } finally { connection?.disconnect() }
    }
}

class VaultAutofillActivity : MainActivity() {
    private var fillChannel: MethodChannel? = null
    private val verifier = Executors.newSingleThreadExecutor()
    override fun getDartEntrypointFunctionName() = "autofillMain"
    override fun getDartEntrypointLibraryUri() = "package:null_vault/main.dart"
    private fun handle() = intent?.getStringExtra("request")
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState != null || VaultFillBroker.get(handle()) == null) { setResult(Activity.RESULT_CANCELED); finish() }
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        fillChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"null/autofill_request")
        fillChannel?.setMethodCallHandler { call,result ->
            val request = VaultFillBroker.get(handle())
            if (request == null) { result.error("fill_expired","Request expired. Return to the app and retry.",null); setResult(Activity.RESULT_CANCELED); finish() }
            else when (call.method) {
                "getRequest" -> verifier.execute {
                    val verified = request.host != null && !request.browser && VaultAssetLinks.verify(request.host, request.packageName, request.certificate)
                    runOnUiThread {
                        try {
                            if (isFinishing || isDestroyed || VaultFillBroker.get(request.id) == null || VaultAppIdentity.certificate(this,request.packageName) != request.certificate) throw IllegalStateException()
                            result.success(mapOf("package" to request.packageName,"certificate" to request.certificate,"browser" to request.browser,"host" to request.host,"websiteVerified" to verified))
                        } catch (_: Exception) { result.error("fill_expired","Request expired. Return to the app and retry.",null); setResult(Activity.RESULT_CANCELED); finish() }
                    }
                }
                "cancel" -> { VaultFillBroker.remove(request.id); result.success(null); setResult(Activity.RESULT_CANCELED); finish() }
                "complete" -> {
                    try {
                        val username = call.argument<String>("username") ?: ""
                        val password = call.argument<String>("password") ?: throw IllegalStateException()
                        if (username.toByteArray(Charsets.UTF_8).size > 4096 || password.toByteArray(Charsets.UTF_8).size !in 1..4096 || VaultAppIdentity.certificate(this,request.packageName) != request.certificate || VaultFillBroker.take(request.id) == null) throw IllegalStateException()
                        val presentation = RemoteViews(packageName,android.R.layout.simple_list_item_1).apply { setTextViewText(android.R.id.text1,"NULL login") }
                        val dataset = Dataset.Builder(presentation).apply {
                            request.username?.let { setValue(it,AutofillValue.forText(username)) }
                            setValue(request.password,AutofillValue.forText(password))
                        }.build()
                        val response = FillResponse.Builder().addDataset(dataset).build()
                        result.success(true); setResult(Activity.RESULT_OK,Intent().putExtra(AutofillManager.EXTRA_AUTHENTICATION_RESULT,response)); finish()
                    } catch (_: Exception) { VaultFillBroker.remove(request.id); result.error("fill_failed","Nothing was filled. Return to the app and retry.",null); setResult(Activity.RESULT_CANCELED); finish() }
                }
                else -> result.notImplemented()
            }
        }
    }
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        VaultFillBroker.remove(handle()); verifier.shutdownNow(); fillChannel?.setMethodCallHandler(null); fillChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
