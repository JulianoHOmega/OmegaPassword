package br.com.omegasoftwarebr.omega_password

import android.annotation.TargetApi
import android.hardware.biometrics.BiometricManager
import android.hardware.biometrics.BiometricPrompt
import android.os.Build
import android.os.CancellationSignal
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyProperties
import android.util.AtomicFile
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    private val channelName = "br.com.omegasoftwarebr.omega_password/biometrics"
    private var cancelPrompt: CancellationSignal? = null
    private var cancelOperation: (() -> Unit)? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result -> handle(call, result) }
    }

    private fun store() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
    private fun alias(id: String) = "omegapassword_biometric_$id"
    private fun record(id: String) = AtomicFile(File(noBackupFilesDir, "bio_$id"))

    @TargetApi(30)
    private fun available(): Boolean =
        Build.VERSION.SDK_INT >= 30 &&
            getSystemService(BiometricManager::class.java)
                .canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG) ==
                BiometricManager.BIOMETRIC_SUCCESS

    private fun clear(id: String) {
        // Remover a chave primeiro torna o conteúdo cifrado inutilizável.
        store().deleteEntry(alias(id))
        record(id).delete()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        try {
            if (call.method == "available") {
                result.success(available())
                return
            }
            val id = call.argument<String>("id")
            if (id == null || !Regex("[a-f0-9]{64}").matches(id)) {
                result.error("invalid", "Cofre inválido.", null)
                return
            }
            if (call.method == "enrolled") {
                result.success(record(id).baseFile.exists())
                return
            }
            if (cancelOperation != null) {
                result.error("busy", "Autenticação em andamento.", null)
                return
            }
            when (call.method) {
                "disable" -> {
                    clear(id)
                    result.success(null)
                }
                "enroll", "unlock" -> {
                    if (Build.VERSION.SDK_INT < 30 || !available()) {
                        result.error("unsupported", "Biometria forte indisponível.", null)
                        return
                    }
                    val credential = call.argument<ByteArray>("credential")
                    if (call.method == "enroll" && credential?.size != 32) {
                        credential?.fill(0)
                        result.error("invalid", "Credencial inválida.", null)
                        return
                    }
                    authenticate(id, call.method == "enroll", credential, result)
                }
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            result.error("biometric", "Não foi possível usar a biometria.", null)
        }
    }

    @TargetApi(30)
    private fun authenticate(id: String, enrolling: Boolean, credential: ByteArray?,
                             result: MethodChannel.Result) {
        var createdKey = false
        var finished = false
        fun finish(success: Boolean, value: Any? = null) {
            if (finished) return
            finished = true
            cancelOperation = null
            cancelPrompt = null
            credential?.fill(0)
            if (!success && createdKey) {
                try { clear(id) } catch (_: Exception) { /* Não expor detalhes. */ }
            }
            if (success) result.success(value)
            else result.error("biometric", "Autenticação cancelada ou indisponível.", null)
        }
        try {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            val file = record(id)
            if (enrolling) {
                check(!file.baseFile.exists())
                // Substitui apenas uma chave órfã de uma tentativa incompleta.
                store().deleteEntry(alias(id))
                createdKey = true
                val key = KeyGenerator.getInstance("AES", "AndroidKeyStore").apply {
                    init(KeyGenParameterSpec.Builder(
                        alias(id), KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                    ).setKeySize(256)
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setUserAuthenticationRequired(true)
                        .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                        .setInvalidatedByBiometricEnrollment(true)
                        .build())
                }.generateKey()
                requireHardwareKey(key)
                cipher.init(Cipher.ENCRYPT_MODE, key)
            } else {
                val key = store().getKey(alias(id), null) as SecretKey
                requireHardwareKey(key)
                val blob = file.readFully()
                check(blob.size == 60) // IV de 12 bytes, credencial de 32, tag GCM de 16.
                cipher.init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, blob.copyOfRange(0, 12)))
            }
            val prompt = BiometricPrompt.Builder(this)
                .setTitle(if (enrolling) "Ativar biometria" else "Desbloquear OmegaPassword")
                .setSubtitle("Confirme sua identidade")
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG)
                .setNegativeButton("Cancelar", mainExecutor) { _, _ -> finish(false) }
                .build()
            val signal = CancellationSignal()
            cancelPrompt = signal
            cancelOperation = { finish(false) }
            prompt.authenticate(BiometricPrompt.CryptoObject(cipher), signal, mainExecutor,
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(auth: BiometricPrompt.AuthenticationResult) {
                        if (finished) return
                        try {
                            val authorized = auth.cryptoObject?.cipher ?: error("cipher")
                            authorized.updateAAD(id.toByteArray(Charsets.UTF_8))
                            if (enrolling) {
                                val encrypted = authorized.doFinal(requireNotNull(credential))
                                val iv = authorized.iv
                                check(iv.size == 12 && encrypted.size == 48)
                                val output = file.startWrite()
                                try {
                                    output.write(iv)
                                    output.write(encrypted)
                                    file.finishWrite(output)
                                } catch (e: Exception) {
                                    file.failWrite(output)
                                    throw e
                                }
                                finish(true)
                            } else {
                                val blob = file.readFully()
                                check(blob.size == 60)
                                val hash = authorized.doFinal(blob.copyOfRange(12, 60))
                                try {
                                    check(hash.size == 32)
                                    finish(true, hash)
                                } finally {
                                    hash.fill(0)
                                }
                            }
                        } catch (_: Exception) {
                            finish(false)
                        }
                    }

                    override fun onAuthenticationError(code: Int, message: CharSequence) {
                        finish(false)
                    }
                    // Impressão/rosto não reconhecido: o sistema permite tentar novamente.
                })
        } catch (_: Exception) {
            finish(false)
        }
    }

    // Não aceitar chaves software-only ou autenticação não aplicada pelo hardware.
    private fun requireHardwareKey(key: SecretKey) {
        val info = SecretKeyFactory.getInstance(key.algorithm, "AndroidKeyStore")
            .getKeySpec(key, KeyInfo::class.java) as KeyInfo
        check(info.isInsideSecureHardware && info.isUserAuthenticationRequirementEnforcedBySecureHardware)
    }

    override fun onDestroy() {
        cancelPrompt?.cancel()
        cancelOperation?.invoke()
        super.onDestroy()
    }
}
