package com.valor.invite_generator

import android.content.Context
import android.content.Intent
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * Owner-key storage + share sheet, no third-party plugins.
 *
 * The owner key is encrypted with an AES-256-GCM key generated inside
 * the Android Keystore (never leaves the secure hardware/TEE where
 * available); only IV + ciphertext are kept in SharedPreferences.
 * The plaintext key is never written to disk or logged.
 */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.valor.invite_generator/secure_store"
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "readOwnerKey" -> result.success(readOwnerKey())
                    "writeOwnerKey" -> {
                        val key = call.argument<String>("key")
                        if (key.isNullOrEmpty()) {
                            result.error("empty", "Owner key is empty", null)
                        } else {
                            writeOwnerKey(key)
                            result.success(null)
                        }
                    }
                    "clearOwnerKey" -> {
                        prefs().edit().clear().apply()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                // Never include key material in the error.
                result.error("secure_store", "Secure storage failed", null)
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.valor.invite_generator/share"
        ).setMethodCallHandler { call, result ->
            if (call.method == "shareText") {
                val text = call.argument<String>("text") ?: ""
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "text/plain"
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                startActivity(Intent.createChooser(intent, null))
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }

    private fun prefs() =
        getSharedPreferences("invite_generator_secure", Context.MODE_PRIVATE)

    private fun secretKey(): SecretKey {
        val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (keyStore.getEntry(KEY_ALIAS, null) as? KeyStore.SecretKeyEntry)?.let {
            return it.secretKey
        }
        val generator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore"
        )
        generator.init(
            KeyGenParameterSpec.Builder(
                KEY_ALIAS,
                KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
            )
                .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                .setKeySize(256)
                .build()
        )
        return generator.generateKey()
    }

    private fun writeOwnerKey(plain: String) {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, secretKey())
        val ciphertext = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        prefs().edit()
            .putString(PREF_IV, Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
            .putString(
                PREF_DATA,
                Base64.encodeToString(ciphertext, Base64.NO_WRAP)
            )
            .apply()
    }

    private fun readOwnerKey(): String? {
        val iv = prefs().getString(PREF_IV, null) ?: return null
        val data = prefs().getString(PREF_DATA, null) ?: return null
        return try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(
                Cipher.DECRYPT_MODE,
                secretKey(),
                GCMParameterSpec(128, Base64.decode(iv, Base64.NO_WRAP))
            )
            String(
                cipher.doFinal(Base64.decode(data, Base64.NO_WRAP)),
                Charsets.UTF_8
            )
        } catch (e: Exception) {
            // Key invalidated (e.g. lock-screen change): drop the blob.
            prefs().edit().clear().apply()
            null
        }
    }

    private companion object {
        const val KEY_ALIAS = "invite_generator_owner_key"
        const val PREF_IV = "owner_key_iv"
        const val PREF_DATA = "owner_key_data"
    }
}
