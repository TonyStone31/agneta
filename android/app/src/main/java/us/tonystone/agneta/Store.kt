package us.tonystone.agneta

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.StrongBoxUnavailableException
import android.util.Base64
import java.security.KeyStore
import java.security.UnrecoverableKeyException
import java.security.MessageDigest
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

/**
 * The computers this phone unlocks, and the finger that opens the vault on the
 * phone itself. The secret for each is encrypted with a key inside the phone's
 * security chip, and the chip uses it once for each fingerprint. The screen PIN
 * does not do.
 */
class Store(context: Context) {
    private val prefs = context.getSharedPreferences("pairing", Context.MODE_PRIVATE)

    private fun text(b: ByteArray) = Base64.encodeToString(b, Base64.NO_WRAP)

    /** A way into the vault with the finger. Each value has the mark in front of its name. */
    open inner class Opener(val mark: String) {
        val id: ByteArray = bytes("id")
        internal val alias: String? get() = prefs.getString(mark + "alias", null)

        protected fun bytes(name: String): ByteArray = Base64.decode(prefs.getString(mark + name, ""), Base64.NO_WRAP)

        /** Raises KeyPermanentlyInvalidatedException once the key is of no use, as after a change of the fingerprints. */
        fun cipherToRead(): Cipher {
            // Android may also have dropped it, with the screen lock for example
            val key = try {
                keys().getKey(alias, null) as? SecretKey
            } catch (_: UnrecoverableKeyException) {
                null
            } ?: throw KeyPermanentlyInvalidatedException()
            return Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.DECRYPT_MODE, key, GCMParameterSpec(128, bytes("nonce"))) }
        }

        fun secret(unlocked: Cipher): ByteArray = unlocked.doFinal(bytes("secret"))
    }

    /** The first one from before there were several has no mark. */
    inner class Computer(mark: String) : Opener(mark) {
        /** The one it was given here, or the one the computer told. */
        val name: String = prefs.getString(mark + "label", null) ?: prefs.getString(mark + NAME, "")!!
        /** When it was last in touch, or 0. */
        val seen: Long get() = prefs.getLong(mark + "seen", 0L)
        /** Tells two of the same name apart. */
        val tag: String get() = id.take(2).joinToString("") { "%02X".format(it) }
        val channelKey: ByteArray get() = bytes("channel")
    }

    val computers: List<Computer> get() = prefs.all.keys.filter { it.endsWith(NAME) }.map { Computer(it.removeSuffix(NAME)) }.sortedBy { it.name.lowercase() }
    /** The finger for the vault here, which needs no computer. Null when it was not set up. */
    private val own: Opener? get() = if (prefs.contains(OWN + "secret")) Opener(OWN) else null

    val isPaired: Boolean get() = prefs.all.keys.any { it.endsWith(NAME) }

    fun find(id: ByteArray): Computer? = computers.find { MessageDigest.isEqual(it.id, id) }

    /** One whose secret opens this vault: its ID stands in the open part at the beginning. */
    fun opens(vault: ByteArray?): Opener? = (listOfNotNull(own) + computers).find { isIn(vault, it.id) }

    fun isIn(vault: ByteArray?, id: ByteArray): Boolean {
        val start = String(vault ?: return false, 0, minOf(vault.size, 8192), Charsets.ISO_8859_1)
        return String(id, Charsets.ISO_8859_1) in start
    }

    /**
     * For a fingerprint prompt; afterwards it encrypts one secret. The key is
     * a new one, so a pairing that is given up leaves the old one working.
     */
    fun cipherToStore(): Pair<String, Cipher> {
        val alias = "unlock-" + Crypto.random(8).joinToString("") { "%02x".format(it) }
        val key = try {
            makeKey(alias, true)
        } catch (_: StrongBoxUnavailableException) {
            makeKey(alias, false)
        }
        return alias to Cipher.getInstance(TRANSFORMATION).apply { init(Cipher.ENCRYPT_MODE, key) }
    }

    /** A computer that is known by this ID is replaced. */
    fun save(name: String, id: ByteArray, channelKey: ByteArray, secret: ByteArray, alias: String, unlocked: Cipher) {
        val sealed = unlocked.doFinal(secret)
        val mark = find(id)?.mark ?: (id.joinToString("") { "%02x".format(it) } + ".")
        check(prefs.edit().putString(mark + NAME, name).putString(mark + "id", text(id)).putString(mark + "channel", text(channelKey))
            .putString(mark + "nonce", text(unlocked.iv)).putString(mark + "secret", text(sealed)).putString(mark + "alias", alias).commit())
        dropKeys()
    }

    /** The ID for the finger of this phone, the same one each time. */
    fun ownId(): ByteArray = prefs.getString(OWN + "id", null)?.let { Base64.decode(it, Base64.NO_WRAP) } ?: Crypto.random(Crypto.ID)

    fun saveOwn(id: ByteArray, secret: ByteArray, alias: String, unlocked: Cipher) {
        val sealed = unlocked.doFinal(secret)
        check(prefs.edit().putString(OWN + "id", text(id)).putString(OWN + "nonce", text(unlocked.iv))
            .putString(OWN + "secret", text(sealed)).putString(OWN + "alias", alias).commit())
        dropKeys()
    }

    fun forgetOwn() = own?.let(::forget)

    fun rename(computer: Computer, name: String) =
        check(prefs.edit().run { if (name.isBlank()) remove(computer.mark + "label") else putString(computer.mark + "label", name.trim()) }.commit())

    /** Not more often than once a minute. */
    fun touch(computer: Computer) {
        val now = System.currentTimeMillis()
        if (now - computer.seen > 60_000) prefs.edit().putLong(computer.mark + "seen", now).apply()
    }

    fun forget(opener: Opener) {
        val edit = prefs.edit()
        // the ID of the own finger is used again, so that the next one takes its place in the vault
        val names = if (opener.mark == OWN) listOf("nonce", "secret", "alias") else listOf(NAME, "id", "channel", "nonce", "secret", "alias", "label", "seen")
        for (name in names) edit.remove(opener.mark + name)
        edit.commit()
        dropKeys()
    }

    private fun keys() = KeyStore.getInstance(PROVIDER).apply { load(null) }

    /** Those of nothing, as from pairings that were given up. */
    private fun dropKeys() {
        val used = computers.map { it.alias } + own?.alias
        val keys = keys()
        for (name in keys.aliases().toList()) if (name !in used) keys.deleteEntry(name)
    }

    private fun makeKey(alias: String, strongBox: Boolean): SecretKey =
        KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, PROVIDER).run {
            init(
                KeyGenParameterSpec.Builder(alias, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setKeySize(256)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setUserAuthenticationRequired(true)
                    .setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG)
                    .setInvalidatedByBiometricEnrollment(true)
                    .setIsStrongBoxBacked(strongBox)
                    .build()
            )
            generateKey()
        }

    private companion object {
        const val NAME = "computer"
        const val OWN = "own."
        const val PROVIDER = "AndroidKeyStore"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
