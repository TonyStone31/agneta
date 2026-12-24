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
        /** No after the fingerprints changed: the secret is gone, the rest is kept. */
        val hasKey: Boolean get() = prefs.contains(mark + "secret")

        protected fun bytes(name: String): ByteArray = Base64.decode(prefs.getString(mark + name, ""), Base64.NO_WRAP)

        /** Raises KeyPermanentlyInvalidatedException once the key is of no use, as after a change of the fingerprints. */
        fun cipherToRead(): Cipher {
            // Android may also have dropped it, with the screen lock for example
            val key = try {
                alias?.let { keys().getKey(it, null) as? SecretKey }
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
        val name: String = prefs.getString(mark + "label", null) ?: prefs.getString(mark + NAME, null) ?: prefs.getString(mark + PHONE, "")!!
        /** It is a phone that connected this one, not a computer. */
        val isPhone: Boolean get() = prefs.getBoolean(mark + "caller", false)
        /** Where a phone that is called is reached: its Bluetooth address. */
        val address: String get() = prefs.getString(mark + "address", "")!!
        /** When it was last in touch, or 0. */
        val seen: Long get() = prefs.getLong(mark + "seen", 0L)
        /** Tells two of the same name apart. */
        val tag: String get() = id.take(2).joinToString("") { "%02X".format(it) }
        val channelKey: ByteArray get() = bytes("channel")
    }

    val computers: List<Computer> get() = prefs.all.keys.filter { it.endsWith(NAME) }.map { Computer(it.removeSuffix(NAME)) }.sortedBy { it.name.lowercase() }
    /** The finger for the vault here, which needs no computer. Null when it was not set up. */
    private val own: Opener? get() = if (prefs.contains(OWN + "secret")) Opener(OWN) else null

    /**
     * The phones this one connected by calling them, which get the vault the
     * way a phone gets it from a computer. They gave no secret, so they open
     * nothing here.
     */
    val phones: List<Computer> get() = prefs.all.keys.filter { it.endsWith(PHONE) }.map { Computer(it.removeSuffix(PHONE)) }.sortedBy { it.name.lowercase() }

    /** address is where it can be called back, or "". */
    fun markPhone(id: ByteArray, address: String) {
        val computer = find(id) ?: return
        check(prefs.edit().putBoolean(computer.mark + "caller", true).putString(computer.mark + "address", address).commit())
    }

    /** The phones this one can call: those it connected, and those that connected it. */
    val callable: List<Computer> get() = phones + computers.filter { it.isPhone && it.address != "" }

    /** For the talks that bring the vault and its files, which a phone that was connected from here may begin too. */
    fun findAny(id: ByteArray): Computer? = find(id) ?: phones.find { MessageDigest.isEqual(it.id, id) }

    /** Everything that gets this vault: the computers, and the phones connected from here. */
    val others: List<Computer> get() = computers + phones

    /**
     * A phone that is known by this ID is replaced. So is one at the same
     * address, which is the same phone connected once more: it gets a new ID
     * each time, and would stand in the list twice. Returns the ones that went.
     */
    fun savePhone(name: String, id: ByteArray, channelKey: ByteArray, address: String): List<Computer> {
        val before = phones.filter { address != "" && it.address == address && !MessageDigest.isEqual(it.id, id) }
        val label = before.firstNotNullOfOrNull { prefs.getString(it.mark + "label", null) }
        before.forEach(::forget)
        val mark = phones.find { MessageDigest.isEqual(it.id, id) }?.mark ?: (id.joinToString("") { "%02x".format(it) } + ".")
        check(prefs.edit().putString(mark + PHONE, name).putString(mark + "id", text(id)).putString(mark + "channel", text(channelKey))
            .putString(mark + "address", address).apply { if (label != null) putString(mark + "label", label) }.commit())
        return before
    }

    /**
     * The same for a phone that connected this one, once it did so again:
     * the entry from the time before goes, and its name here is kept.
     */
    fun dropEarlier(id: ByteArray): List<Computer> {
        val now = find(id) ?: return emptyList()
        val before = computers.filter { it.isPhone && now.address != "" && it.address == now.address && it.mark != now.mark }
        val label = before.firstNotNullOfOrNull { prefs.getString(it.mark + "label", null) }
        before.forEach(::forget)
        if (label != null && !prefs.contains(now.mark + "label")) prefs.edit().putString(now.mark + "label", label).commit()
        return before
    }

    val isPaired: Boolean get() = prefs.all.keys.any { it.endsWith(NAME) || it.endsWith(PHONE) } || hasPeople
    /** People that shared groups go to; People keeps them. Their phones call this one too. */
    private val peoplePrefs = context.getSharedPreferences("people", Context.MODE_PRIVATE)
    private val hasPeople get() = peoplePrefs.all.isNotEmpty()

    fun find(id: ByteArray): Computer? = computers.find { MessageDigest.isEqual(it.id, id) }

    /** One whose secret opens this vault: its ID stands in the open part at the beginning. */
    fun opens(vault: ByteArray?): Opener? = (listOfNotNull(own) + computers).find { it.hasKey && isIn(vault, it.id) }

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

    /**
     * The person turned the fingerprint or face off for the passwords here. A
     * key that a computer gave may still open them, as it unlocks that
     * computer, so the choice is kept apart from the keys.
     */
    var fingerOff: Boolean
        get() = prefs.getBoolean(OWN + "off", false)
        set(value) = check(prefs.edit().run { if (value) putBoolean(OWN + "off", true) else remove(OWN + "off") }.commit())

    /** What the fingerprint or face opens the passwords on this phone with, or null when it is off. */
    fun opensHere(vault: ByteArray?): Opener? = if (fingerOff) null else opens(vault)

    /** What this phone calls itself to the computers and phones it is connected with: the model, unless the person chose a name. */
    var ownName: String
        get() = prefs.getString(OWN + "name", null)?.takeIf { it.isNotBlank() } ?: android.os.Build.MODEL
        set(value) = check(prefs.edit().run {
            val name = value.filter { !it.isISOControl() && it !in "<>&" }.trim().take(40)
            if (name == "") remove(OWN + "name") else putString(OWN + "name", name)
        }.commit())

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
        val names = if (opener.mark == OWN) listOf("nonce", "secret", "alias") else listOf(NAME, PHONE, "address", "caller", "id", "channel", "nonce", "secret", "alias", "label", "seen")
        for (name in names) edit.remove(opener.mark + name)
        edit.commit()
        dropKeys()
    }

    /**
     * Android threw the keys away, all at once, as it does when a fingerprint
     * or face is added. The secrets they sealed are of no use anymore. The
     * computers and phones stay: the vault still goes back and forth with
     * them, and one that is connected again takes its old place.
     */
    fun loseKeys() {
        val edit = prefs.edit()
        for (mark in computers.map { it.mark } + OWN) for (name in listOf("nonce", "secret", "alias")) edit.remove(mark + name)
        edit.commit()
        dropKeys()
    }

    /** The computers this phone no longer unlocks, until they are connected again. */
    val withoutKey: List<Computer> get() = computers.filter { !it.isPhone && !it.hasKey }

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
        const val PHONE = "phone"
        const val OWN = "own."
        const val PROVIDER = "AndroidKeyStore"
        const val TRANSFORMATION = "AES/GCM/NoPadding"
    }
}
