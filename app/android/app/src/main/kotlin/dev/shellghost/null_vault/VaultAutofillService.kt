package dev.shellghost.null_vault

import android.app.PendingIntent
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.CancellationSignal
import android.os.SystemClock
import android.service.autofill.AutofillService
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveRequest
import android.text.InputType
import android.view.View
import android.view.autofill.AutofillId
import android.widget.RemoteViews
import java.net.URI
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

data class VaultFillRequest(val id: String, val packageName: String, val certificate: String,
    val browser: Boolean, val host: String?, val username: AutofillId?, val password: AutofillId,
    val expires: Long)

object VaultFillBroker {
    private val requests = linkedMapOf<String, VaultFillRequest>()
    @Synchronized fun add(value: VaultFillRequest) {
        requests.entries.removeAll { it.value.expires <= SystemClock.elapsedRealtime() }
        while (requests.size >= 4) requests.remove(requests.keys.first())
        requests[value.id] = value
    }
    @Synchronized fun get(id: String?): VaultFillRequest? {
        val request = requests[id] ?: return null
        if (request.expires <= SystemClock.elapsedRealtime()) { requests.remove(id); return null }
        return request
    }
    @Synchronized fun remove(id: String?) { requests.remove(id) }
    @Synchronized fun take(id: String): VaultFillRequest? { val value = get(id); requests.remove(id); return value }
}

object VaultAppIdentity {
    fun certificate(context: Context, packageName: String): String {
        val info = context.packageManager.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        val signatures = info.signingInfo?.apkContentsSigners ?: throw IllegalStateException()
        if (signatures.size != 1) throw IllegalStateException()
        return MessageDigest.getInstance("SHA-256").digest(signatures[0].toByteArray()).joinToString("") { "%02x".format(it) }
    }
    fun browser(context: Context, packageName: String): Boolean {
        val intent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse("https://null.example")).addCategory(Intent.CATEGORY_BROWSABLE)
        return context.packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY).any { it.activityInfo.packageName == packageName }
    }
    fun host(domain: String): String {
        if (domain.length !in 1..253 || domain.endsWith('.') || !Regex("[a-zA-Z0-9-]+(\\.[a-zA-Z0-9-]+)*").matches(domain)) throw IllegalStateException()
        if (domain.split('.').any { it.length > 63 || it.startsWith('-') || it.endsWith('-') }) throw IllegalStateException()
        return domain.lowercase(java.util.Locale.ROOT)
    }
}

/** Never reads existing field values, plaintext vault contents or stored keys. */
class VaultAutofillService : AutofillService() {
    override fun onFillRequest(request: FillRequest, cancellationSignal: CancellationSignal, callback: FillCallback) {
        var handle: String? = null
        try {
            if (cancellationSignal.isCanceled || request.fillContexts.isEmpty() || request.flags and FillRequest.FLAG_COMPATIBILITY_MODE_REQUEST != 0) { callback.onSuccess(null); return }
            val structure = request.fillContexts.last().structure
            if (structure.windowNodeCount !in 1..4) throw IllegalStateException()
            val packageName = structure.activityComponent.packageName
            if (packageName == packageName() || packageName.length > 200) { callback.onSuccess(null); return }
            val certificate = VaultAppIdentity.certificate(this, packageName)
            val browser = VaultAppIdentity.browser(this, packageName)
            val passwords = mutableListOf<AutofillId>(); val usernames = mutableListOf<AutofillId>(); val domains = mutableSetOf<String>()
            var nodes = 0
            fun scan(node: AssistStructure.ViewNode, depth: Int) {
                if (++nodes > 512 || depth > 24) throw IllegalStateException()
                val domain = node.webDomain
                if (!domain.isNullOrEmpty()) {
                    if (node.webScheme != "https") throw IllegalStateException()
                    domains.add(VaultAppIdentity.host(domain))
                }
                val id = node.autofillId
                if (id != null && node.autofillType == View.AUTOFILL_TYPE_TEXT && node.visibility == View.VISIBLE) {
                    val rawHints = node.autofillHints ?: emptyArray()
                    if (rawHints.size > 16 || rawHints.any { it.length > 64 }) throw IllegalStateException()
                    val hints = rawHints.map { it.lowercase(java.util.Locale.ROOT) }
                    val attributes = node.htmlInfo?.attributes ?: emptyList()
                    if (attributes.size > 32) throw IllegalStateException()
                    val html = mutableMapOf<String,String>()
                    for (attribute in attributes) {
                        val name = attribute.first.lowercase(java.util.Locale.ROOT)
                        // Do not read HTML values or other existing field content.
                        if (name == "type" || name == "autocomplete") {
                            if (attribute.second.length > 128) throw IllegalStateException()
                            html[name] = attribute.second.lowercase(java.util.Locale.ROOT)
                        }
                    }
                    val variation = node.inputType and InputType.TYPE_MASK_VARIATION
                    val password = hints.contains("password") || html["type"] == "password" || html["autocomplete"] == "current-password" || variation == InputType.TYPE_TEXT_VARIATION_PASSWORD || variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD
                    val username = hints.any { it == "username" || it == "emailaddress" } || html["autocomplete"] in listOf("username", "email") || variation == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS || variation == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS
                    if (html["autocomplete"] != "new-password" && !hints.contains("newpassword")) {
                        if (password) passwords.add(id) else if (username) usernames.add(id)
                    }
                }
                for (i in 0 until node.childCount) scan(node.getChildAt(i), depth + 1)
            }
            for (i in 0 until structure.windowNodeCount) scan(structure.getWindowNodeAt(i).rootViewNode, 0)
            if (passwords.distinct().size != 1 || usernames.distinct().size > 1 || domains.size > 1 || (browser && domains.size != 1)) { callback.onSuccess(null); return }
            val nonce = ByteArray(16).also { SecureRandom().nextBytes(it) }
            val id = Base64.getUrlEncoder().withoutPadding().encodeToString(nonce)
            handle = id
            val target = VaultFillRequest(id, packageName, certificate, browser, domains.firstOrNull(), usernames.firstOrNull(), passwords.single(), SystemClock.elapsedRealtime() + 120000)
            VaultFillBroker.add(target)
            cancellationSignal.setOnCancelListener { VaultFillBroker.remove(id) }
            val intent = Intent(this, VaultAutofillActivity::class.java).putExtra("request", id).setData(android.net.Uri.parse("null-autofill:$id"))
            val authentication = PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_ONE_SHOT or PendingIntent.FLAG_IMMUTABLE)
            val presentation = RemoteViews(packageName(), android.R.layout.simple_list_item_1).apply { setTextViewText(android.R.id.text1,"Unlock NULL to fill") }
            val ids = listOfNotNull(target.username, target.password).toTypedArray()
            if (cancellationSignal.isCanceled) { VaultFillBroker.remove(id); callback.onSuccess(null); return }
            callback.onSuccess(FillResponse.Builder().setAuthentication(ids,authentication.intentSender,presentation).build())
        } catch (_: Exception) { VaultFillBroker.remove(handle); callback.onSuccess(null) }
    }
    private fun packageName() = applicationContext.packageName
    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) { callback.onSuccess() }
}
