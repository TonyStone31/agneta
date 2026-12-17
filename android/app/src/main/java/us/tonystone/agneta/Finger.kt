package us.tonystone.agneta

import android.app.Activity
import android.hardware.biometrics.BiometricManager.Authenticators.BIOMETRIC_STRONG
import android.hardware.biometrics.BiometricPrompt
import android.os.CancellationSignal
import javax.crypto.Cipher

/** Shows Android's fingerprint prompt; done gets null when it was given up. */
fun askFinger(activity: Activity, title: String, subtitle: String, text: String, cipher: Cipher, stop: CancellationSignal, done: (Cipher?, String) -> Unit) {
    val prompt = BiometricPrompt.Builder(activity)
        .setTitle(title)
        .setSubtitle(subtitle)
        .setDescription(text)
        .setAllowedAuthenticators(BIOMETRIC_STRONG)
        .setNegativeButton("Cancel", activity.mainExecutor) { _, _ -> done(null, "") }
        .build()
    prompt.authenticate(BiometricPrompt.CryptoObject(cipher), stop, activity.mainExecutor, object : BiometricPrompt.AuthenticationCallback() {
        override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) = done(result.cryptoObject?.cipher, "")
        override fun onAuthenticationError(code: Int, message: CharSequence?) =
            done(null, if (code == BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED || code == BiometricPrompt.BIOMETRIC_ERROR_CANCELED) "" else message?.toString() ?: "")
    })
}
