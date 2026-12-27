package dev.shellghost.null_vault

import android.app.Activity
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import android.util.Base64
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/** OS-authenticated encryption only; no password or unwrapped key is persisted. */
class DeviceUnlock(private val activity: Activity) {
    private var signal: CancellationSignal? = null
    private var pending: MethodChannel.Result? = null
    private var capsule: ByteArray? = null
    private var newAlias: String? = null
    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    private fun alias(id: String) = "NULL.device.v1.$id"
    private fun file(id: String) = AtomicFile(File(activity.noBackupFilesDir, "device-unlock-$id.json"))
    private fun digest(header: ByteArray) = MessageDigest.getInstance("SHA-256").digest(header).joinToString("") { "%02x".format(it) }
    private fun available(): Boolean {
        val manager = activity.getSystemService(BiometricManager::class.java)
        return if (Build.VERSION.SDK_INT >= 30) manager.canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) == BiometricManager.BIOMETRIC_SUCCESS
        else manager.canAuthenticate() == BiometricManager.BIOMETRIC_SUCCESS
    }
    private fun remove(id: String) { store().deleteEntry(alias(id)); file(id).delete() }
    private fun finish(code: String? = null, data: Any? = null) {
        val result = pending ?: return
        pending = null; signal = null; capsule?.fill(0); capsule = null
        if (code != null) newAlias?.let { try { store().deleteEntry(it) } catch (_: Exception) {} }
        newAlias = null
        if (code == null) result.success(data) else result.error(code, "Use the master password to open NULL.", null)
    }
    fun cancel() { signal?.cancel(); finish("device_cancelled") }

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "cancel") { cancel(); result.success(null); return }
        val id = call.argument<String>("vaultId")
        val header = call.argument<ByteArray>("header")
        if (id == null || !Regex("[a-zA-Z0-9_-]{22,64}").matches(id) || header == null || header.size !in 1..2048) {
            result.error("device_invalid", "Use the master password to open NULL.", null); return
        }
        val headerDigest = digest(header)
        try {
            when (call.method) {
                "status" -> {
                    var enrolled = false
                    try {
                        val raw = file(id).readFully()
                        if (raw.size <= 16384) {
                            val data = JSONObject(String(raw, Charsets.UTF_8))
                            enrolled = data.getInt("version") == 1 && data.getString("header") == headerDigest && store().containsAlias(alias(id))
                        }
                    } catch (_: Exception) {}
                    result.success(mapOf("available" to available(), "enrolled" to enrolled))
                }
                "disable" -> { cancel(); remove(id); result.success(null) }
                "enroll", "unlock" -> {
                    if (pending != null || !available()) { result.error("device_unavailable", "Use the master password to open NULL.", null); return }
                    val enrolling = call.method == "enroll"
                    var input: JSONObject? = null
                    if (enrolling) {
                        val data = call.argument<ByteArray>("capsule")
                        if (data == null || data.size !in 34..4096) { result.error("device_invalid", "Use the master password to open NULL.", null); return }
                        capsule = data
                        remove(id)
                        val spec = KeyGenParameterSpec.Builder(alias(id), KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                            .setBlockModes(KeyProperties.BLOCK_MODE_GCM).setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                            .setKeySize(256).setUserAuthenticationRequired(true).setInvalidatedByBiometricEnrollment(true)
                        if (Build.VERSION.SDK_INT >= 30) spec.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                        else spec.setUserAuthenticationValidityDurationSeconds(-1)
                        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply { init(spec.build()); generateKey() }
                        newAlias = alias(id)
                    } else {
                        val raw = file(id).readFully()
                        if (raw.size > 16384) throw IllegalStateException()
                        input = JSONObject(String(raw, Charsets.UTF_8))
                        if (input.getInt("version") != 1 || input.getString("header") != headerDigest) throw IllegalStateException()
                    }
                    val key = store().getKey(alias(id), null) as SecretKey
                    val cipher = Cipher.getInstance("AES/GCM/NoPadding")
                    if (enrolling) cipher.init(Cipher.ENCRYPT_MODE, key)
                    else {
                        val iv = Base64.decode(input!!.getString("iv"), Base64.NO_WRAP)
                        if (iv.size != 12) throw IllegalStateException()
                        cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, iv))
                    }
                    val authenticatedContext = header.copyOf()
                    val ciphertext = if (enrolling) null else Base64.decode(input!!.getString("ciphertext"), Base64.NO_WRAP)
                    if (!enrolling && ciphertext!!.size !in 50..4112) throw IllegalStateException()
                    pending = result; signal = CancellationSignal()
                    val prompt = BiometricPrompt.Builder(activity).setTitle(if (enrolling) "Enable NULL biometric unlock" else "Unlock NULL")
                        .setSubtitle("Authorize the protected vault key operation")
                        .setNegativeButton("Use master password", activity.mainExecutor) { _, _ -> if (pending === result) cancel() }
                    if (Build.VERSION.SDK_INT >= 30) prompt.setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                    else prompt.setDeviceCredentialAllowed(false)
                    prompt.build().authenticate(BiometricPrompt.CryptoObject(cipher), signal!!, activity.mainExecutor,
                        object : BiometricPrompt.AuthenticationCallback() {
                            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) { if (pending === result) finish("device_cancelled") }
                            override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                                if (pending !== result || activity.isFinishing || activity.isDestroyed) return
                                var phase = "authorization"
                                try {
                                    val authorized = auth.cryptoObject?.cipher ?: throw IllegalStateException()
                                    if (authorized !== cipher) throw IllegalStateException()
                                    authorized.updateAAD(authenticatedContext)
                                    if (enrolling) {
                                        phase = "encryption"
                                        val encrypted = authorized.doFinal(capsule!!)
                                        phase = "metadata"
                                        val json = JSONObject().put("version",1).put("header",headerDigest)
                                            .put("iv",Base64.encodeToString(authorized.iv,Base64.NO_WRAP))
                                            .put("ciphertext",Base64.encodeToString(encrypted,Base64.NO_WRAP)).toString().toByteArray(Charsets.UTF_8)
                                        phase = "storage"
                                        val destination = file(id); val output = destination.startWrite()
                                        try { output.write(json); destination.finishWrite(output) } catch (e: Exception) { destination.failWrite(output); throw e }
                                        finish(data = true)
                                    } else {
                                        phase = "decryption"
                                        val plain = authorized.doFinal(ciphertext!!)
                                        try { if (plain.size !in 34..4096) throw IllegalStateException(); finish(data = plain) }
                                        finally { plain.fill(0) }
                                    }
                                } catch (error: Exception) {
                                    val reason = when(error) {
                                        is android.security.keystore.UserNotAuthenticatedException -> "authentication"
                                        is javax.crypto.IllegalBlockSizeException -> "operation"
                                        is IllegalStateException -> "state"
                                        is NullPointerException -> "input"
                                        else -> "unavailable"
                                    }
                                    finish("device_invalidated_${phase}_$reason")
                                } finally { authenticatedContext.fill(0) }
                            }
                        })
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            capsule?.fill(0); capsule = null
            if (pending != null) finish("device_invalidated") else {
                newAlias?.let { try { store().deleteEntry(it) } catch (_: Exception) {} }; newAlias = null
                result.error("device_invalidated", "Use the master password to open NULL.", null)
            }
        } finally { header.fill(0) }
    }
}
