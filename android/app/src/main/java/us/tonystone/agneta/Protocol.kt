package us.tonystone.agneta

import java.io.DataInputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.math.BigInteger
import java.security.KeyFactory
import java.security.KeyPair
import java.security.KeyPairGenerator
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.interfaces.ECPublicKey
import java.security.spec.ECGenParameterSpec
import java.security.spec.ECPoint
import java.security.spec.ECPublicKeySpec
import javax.crypto.Cipher
import javax.crypto.KeyAgreement
import javax.crypto.Mac
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec

// The talk between the desktop and the phone. The other half is phonelink.pas;
// the two have to agree byte for byte, and what goes over is described there.

class ProtocolError(text: String) : IOException(text)

/** Messages over any pair of streams: two bytes of length, then the message. */
class Wire(input: InputStream, private val output: OutputStream) {
    private val input = DataInputStream(input)

    fun send(message: ByteArray) {
        // two bytes say how long it is
        if (message.size > 0xFFFF) throw ProtocolError("too long")
        output.write(byteArrayOf((message.size shr 8).toByte(), message.size.toByte()) + message)
        output.flush()
    }

    fun receive(limit: Int = 1024): ByteArray {
        val size = input.readUnsignedShort()
        if (size == 0 || size > limit) throw ProtocolError("bad length")
        return ByteArray(size).also(input::readFully)
    }

    /**
     * Until the computer hangs up, which it does once it has everything.
     * Android may drop what is still on its way when the phone closes first.
     */
    fun waitForEnd() {
        runCatching { while (input.read() >= 0) Unit }
    }
}

object Crypto {
    const val POINT = 65
    const val NONCE = 16
    const val HASH = 32
    const val SECRET = 32
    const val ID = 16
    const val KEM_SEED = 64
    const val KEM_SEALED = 1568
    private const val GCM_NONCE = 12

    fun random(count: Int) = ByteArray(count).also(SecureRandom()::nextBytes)

    fun sha256(vararg parts: ByteArray): ByteArray =
        MessageDigest.getInstance("SHA-256").run { parts.forEach(::update); digest() }

    fun hmac(key: ByteArray, vararg parts: ByteArray): ByteArray =
        Mac.getInstance("HmacSHA256").run { init(SecretKeySpec(key, "HmacSHA256")); parts.forEach(::update); doFinal() }

    /** HKDF with one block of output. */
    fun derive(salt: ByteArray, secret: ByteArray, info: ByteArray) =
        hmac(hmac(salt, secret), info, byteArrayOf(1))

    fun newKeys(): KeyPair =
        KeyPairGenerator.getInstance("EC").run { initialize(ECGenParameterSpec("secp256r1")); generateKeyPair() }

    private fun fixed(n: BigInteger): ByteArray {
        val raw = n.toByteArray()
        return ByteArray(32).also { out ->
            val from = maxOf(0, raw.size - 32)
            raw.copyInto(out, 32 - (raw.size - from), from)
        }
    }

    fun point(keys: KeyPair): ByteArray =
        (keys.public as ECPublicKey).w.let { byteArrayOf(4) + fixed(it.affineX) + fixed(it.affineY) }

    /** The shared secret. A point that is not on the curve is refused. */
    fun agree(own: KeyPair, theirs: ByteArray): ByteArray {
        if (theirs.size != POINT || theirs[0] != 4.toByte()) throw ProtocolError("bad key")
        val x = BigInteger(1, theirs.copyOfRange(1, 33))
        val y = BigInteger(1, theirs.copyOfRange(33, 65))
        val spec = (own.public as ECPublicKey).params
        val p = (spec.curve.field as java.security.spec.ECFieldFp).p
        val right = x.pow(3).add(spec.curve.a.multiply(x)).add(spec.curve.b).mod(p)
        if (x >= p || y >= p || y.pow(2).mod(p) != right) throw ProtocolError("bad key")
        val key = KeyFactory.getInstance("EC").generatePublic(ECPublicKeySpec(ECPoint(x, y), spec))
        return KeyAgreement.getInstance("ECDH").run { init(own.private); doPhase(key, true); generateSecret() }
    }

    fun seal(key: ByteArray, plain: ByteArray, bound: ByteArray): ByteArray {
        val nonce = random(GCM_NONCE)
        return nonce + gcm(Cipher.ENCRYPT_MODE, key, nonce, bound).doFinal(plain)
    }

    fun open(key: ByteArray, sealed: ByteArray, bound: ByteArray): ByteArray {
        if (sealed.size < GCM_NONCE + 16) throw ProtocolError("cut short")
        return gcm(Cipher.DECRYPT_MODE, key, sealed.copyOf(GCM_NONCE), bound).doFinal(sealed, GCM_NONCE, sealed.size - GCM_NONCE)
    }

    private fun gcm(mode: Int, key: ByteArray, nonce: ByteArray, bound: ByteArray) =
        Cipher.getInstance("AES/GCM/NoPadding").apply {
            init(mode, SecretKeySpec(key, "AES"), GCMParameterSpec(128, nonce))
            updateAAD(bound)
        }

    /** The number both screens show. */
    fun number(bytes: ByteArray, digits: Int): String {
        val hash = sha256("number".toByteArray(), bytes)
        val value = hash.take(4).fold(0L) { sum, b -> sum * 256 + (b.toInt() and 255) }
        return (value % BigInteger.TEN.pow(digits).toLong()).toString().padStart(digits, '0')
    }
}

private val PAIRING = "Agneta pair 2".toByteArray()
/** The pairing with another person, who gets shared groups and nothing else. Its keys fit no other talk. */
val PERSON_PAIRING = "Agneta person 1".toByteArray()
private val UNLOCKING = "Agneta unlock 1".toByteArray()
private val VAULT = "Agneta vault 1".toByteArray()
private val APP = "Agneta app 1".toByteArray()
private val HOLD = "Agneta hold 1".toByteArray()
private val FILES = "Agneta files 1".toByteArray()

private fun text(bytes: ByteArray) =
    String(bytes).filter { !it.isISOControl() }.take(40).ifBlank { "computer" }

/** One pairing. The steps have to be called in this order. */
class Pairing @JvmOverloads constructor(private val wire: Wire, first: ByteArray, phoneName: String, purpose: ByteArray = PAIRING) {
    val computer: String
    /** Where the call came from: a Bluetooth address, for a phone that is called back later. */
    var from = ""
    /** Six digits; the same on the computer unless somebody sits in between. */
    val number: String
    lateinit var channelKey: ByteArray
        private set
    private lateinit var fromPhone: ByteArray
    private lateinit var bound: ByteArray
    private val transcript: ByteArray
    private val curveSecret: ByteArray
    private val seed = Crypto.random(Crypto.KEM_SEED)

    init {
        if (first.size < 2 + Crypto.HASH || first[1] != 2.toByte()) throw ProtocolError("other version")
        val promise = first.copyOfRange(2, 2 + Crypto.HASH)
        val computerName = first.copyOfRange(2 + Crypto.HASH, first.size)
        computer = text(computerName)
        val keys = Crypto.newKeys()
        val nonce = Crypto.random(Crypto.NONCE)
        val name = phoneName.toByteArray().let { it.copyOf(minOf(it.size, 60)) }
        val own = Crypto.point(keys) + nonce + Vault.kemKey(seed)
        wire.send(byteArrayOf('p'.code.toByte()) + own + name)

        // Only now does the computer show its key. It promised it before it
        // saw ours, so nobody in between can look for keys that fit the number.
        val reveal = wire.receive()
        if (reveal.size != 1 + Crypto.POINT + Crypto.NONCE || reveal[0] != 'R'.code.toByte()) throw ProtocolError("unexpected")
        val theirs = reveal.copyOfRange(1, reveal.size)
        if (!MessageDigest.isEqual(promise, Crypto.sha256(purpose, theirs, computerName))) throw ProtocolError("broken promise")
        curveSecret = Crypto.agree(keys, theirs.copyOf(Crypto.POINT))
        transcript = Crypto.sha256(purpose, theirs, own, byteArrayOf(computerName.size.toByte()), computerName, name)
        number = Crypto.number(transcript, 6)
    }

    /** Waits until the number was confirmed on the computer: ID, then secret. */
    fun receiveSecret(): Pair<ByteArray, ByteArray> {
        val message = wire.receive(2048)
        if (message[0] != 'S'.code.toByte() || message.size < 1 + Crypto.KEM_SEALED) throw ProtocolError("stopped on the computer")
        val sealed = message.copyOfRange(1, 1 + Crypto.KEM_SEALED)
        // from the curve and from ML-KEM: both would have to be broken
        val both = curveSecret + Vault.kemSecret(seed, sealed)
        bound = Crypto.sha256(transcript, sealed)
        channelKey = Crypto.derive(bound, both, "channel".toByteArray())
        fromPhone = Crypto.derive(bound, both, "from phone".toByteArray())
        val fromComputer = Crypto.derive(bound, both, "from computer".toByteArray())
        val plain = Crypto.open(fromComputer, message.copyOfRange(1 + Crypto.KEM_SEALED, message.size), bound)
        if (plain.size != Crypto.ID + Crypto.SECRET) throw ProtocolError("unexpected")
        return plain.copyOf(Crypto.ID) to plain.copyOfRange(Crypto.ID, plain.size)
    }

    fun confirmStored() =
        wire.send(byteArrayOf('k'.code.toByte()) + Crypto.seal(fromPhone, "stored".toByteArray(), bound))
}

/** The computer's public key out of a request, which has to be from the paired one. */
internal fun checked(message: ByteArray, channelKey: ByteArray): ByteArray {
    val signed = message.copyOf(message.size - Crypto.HASH)
    if (!MessageDigest.isEqual(message.copyOfRange(signed.size, message.size), Crypto.hmac(channelKey, "ask".toByteArray(), signed)))
        throw ProtocolError("not the paired computer")
    return message.copyOfRange(2 + Crypto.ID, 2 + Crypto.ID + Crypto.POINT)
}

/** The computer brings the vault, still sealed, or a newer version of this app. */
class Delivery(private val wire: Wire, message: ByteArray, channelKey: ByteArray) {
    private val own: ByteArray
    private val fromPhone: ByteArray
    private val fromComputer: ByteArray
    private val transcript: ByteArray

    init {
        val theirs = checked(message, channelKey)
        val keys = Crypto.newKeys()
        own = Crypto.point(keys)
        transcript = Crypto.sha256(when (message[0].toInt().toChar()) { 'A' -> APP; 'H' -> HOLD; 'F' -> FILES; else -> VAULT }, message, own)
        val shared = Crypto.derive(channelKey, Crypto.agree(keys, theirs), transcript)
        fromPhone = Crypto.derive(transcript, shared, "from phone".toByteArray())
        fromComputer = Crypto.derive(transcript, shared, "from computer".toByteArray())
    }

    /** asksApp: the person asked for a newer version of this app. */
    fun answer(wanted: Boolean, changed: Boolean, have: ByteArray?, appVersion: String, asksApp: Boolean = false) = wire.send(
        byteArrayOf('v'.code.toByte()) + own +
            Crypto.seal(
                fromPhone, byteArrayOf(((if (!wanted) 0 else if (changed) 2 else 1) or (if (asksApp) 4 else 0)).toByte()) +
                    (have?.let { Crypto.sha256(it) } ?: ByteArray(Crypto.HASH)) + appVersion.toByteArray(), transcript
            )
    )

    fun answerApp(appVersion: String) =
        wire.send(byteArrayOf('a'.code.toByte()) + own + Crypto.seal(fromPhone, appVersion.toByteArray(), transcript))

    fun answerHold() = wire.send(byteArrayOf('h'.code.toByte()) + own + Crypto.seal(fromPhone, "here".toByteArray(), transcript))

    private var told = 0

    /** Over the line that stays open: "walking" or "changed". */
    @Synchronized
    fun tell(news: String) = wire.send(byteArrayOf('n'.code.toByte()) + Crypto.seal(fromPhone, news.toByteArray(), transcript + place(told++)))

    private fun place(n: Int) = byteArrayOf((n shr 24).toByte(), (n shr 16).toByte(), (n shr 8).toByte(), n.toByte())

    private fun send(data: ByteArray) {
        wire.send(byteArrayOf('D'.code.toByte()) + Crypto.seal(fromPhone, place(data.size) + Crypto.sha256(data), transcript))
        for (at in data.indices step PIECE)
            wire.send(Crypto.seal(fromPhone, data.copyOfRange(at, minOf(at + PIECE, data.size)), transcript + place(at)))
    }

    /** What the computer sends, or null when it asked for ours instead, or says with hasIt that it has the same. */
    fun receive(have: ByteArray?, hasIt: () -> Unit = {}): ByteArray? {
        val message = wire.receive()
        if (message[0] == 'B'.code.toByte() && have != null) {
            if (!Crypto.open(fromComputer, message.copyOfRange(1, message.size), transcript).contentEquals("have".toByteArray())) throw ProtocolError("unexpected")
            hasIt()
            confirmStored()
            return null
        }
        if (message[0] == 'G'.code.toByte() && have != null) {
            if (!Crypto.open(fromComputer, message.copyOfRange(1, message.size), transcript).contentEquals("give".toByteArray())) throw ProtocolError("unexpected")
            send(have)
            return null
        }
        if (message[0] != 'D'.code.toByte()) throw ProtocolError("unexpected")
        val head = Crypto.open(fromComputer, message.copyOfRange(1, message.size), transcript)
        if (head.size != 4 + Crypto.HASH) throw ProtocolError("unexpected")
        val size = head.take(4).fold(0L) { sum, b -> sum * 256 + (b.toInt() and 255) }
        if (size > LIMIT) throw ProtocolError("too big")
        val data = ByteArray(size.toInt())
        var filled = 0
        while (filled < data.size) {
            val piece = Crypto.open(fromComputer, wire.receive(0xFFFF), transcript + place(filled))
            if (piece.isEmpty() || piece.size > data.size - filled) throw ProtocolError("bad length")
            piece.copyInto(data, filled)
            filled += piece.size
        }
        if (!MessageDigest.isEqual(head.copyOfRange(4, head.size), Crypto.sha256(data))) throw ProtocolError("changed on the way")
        return data
    }

    /** The files of attachments this phone has, by their IDs. */
    fun answerFiles(have: List<ByteArray>) = wire.send(
        byteArrayOf('f'.code.toByte()) + own + Crypto.seal(fromPhone, have.fold(ByteArray(0)) { all, id -> all + id }, transcript)
    )

    class FileList(val coming: Int, val wanted: List<ByteArray>, val named: List<ByteArray>)

    fun receiveFileList(): FileList {
        val message = wire.receive(0xFFFF)
        if (message[0] != 'L'.code.toByte()) throw ProtocolError("unexpected")
        val list = Crypto.open(fromComputer, message.copyOfRange(1, message.size), transcript + "list".toByteArray())
        if (list.size < 8 || (list.size - 8) % Crypto.ID != 0) throw ProtocolError("bad length")
        val coming = list.copyOf(4).fold(0L) { sum, b -> sum * 256 + (b.toInt() and 255) }
        val wanted = list.copyOfRange(4, 8).fold(0L) { sum, b -> sum * 256 + (b.toInt() and 255) }
        val ids = (8 until list.size step Crypto.ID).map { list.copyOfRange(it, it + Crypto.ID) }
        if (coming > 100000 || wanted > ids.size) throw ProtocolError("bad length")
        return FileList(coming.toInt(), ids.take(wanted.toInt()), ids.drop(wanted.toInt()))
    }

    private fun partText(what: String, n: Int) = transcript + what.toByteArray() + place(n)

    /** One file from the computer: its ID and what it is. */
    fun receivePart(n: Int, moved: () -> Unit = {}): Pair<ByteArray, ByteArray> {
        val message = wire.receive()
        if (message[0] != 'D'.code.toByte()) throw ProtocolError("unexpected")
        val head = Crypto.open(fromComputer, message.copyOfRange(1, message.size), partText("file", n))
        if (head.size != 4 + Crypto.HASH + Crypto.ID) throw ProtocolError("unexpected")
        val size = head.take(4).fold(0L) { sum, b -> sum * 256 + (b.toInt() and 255) }
        if (size > FILE_LIMIT) throw ProtocolError("too big")
        val data = ByteArray(size.toInt())
        val text = partText("part", n)
        var filled = 0
        while (filled < data.size) {
            val piece = Crypto.open(fromComputer, wire.receive(0xFFFF), text + place(filled))
            if (piece.isEmpty() || piece.size > data.size - filled) throw ProtocolError("bad length")
            piece.copyInto(data, filled)
            filled += piece.size
            moved()
        }
        if (!MessageDigest.isEqual(head.copyOfRange(4, 4 + Crypto.HASH), Crypto.sha256(data))) throw ProtocolError("changed on the way")
        return head.copyOfRange(4 + Crypto.HASH, head.size) to data
    }

    /** One the computer asked for; empty when it is not here. */
    fun sendPart(n: Int, id: ByteArray, data: ByteArray, moved: () -> Unit = {}) {
        wire.send(byteArrayOf('D'.code.toByte()) + Crypto.seal(fromPhone, place(data.size) + Crypto.sha256(data) + id, partText("file", n)))
        val text = partText("part", n)
        for (at in data.indices step PIECE) {
            wire.send(Crypto.seal(fromPhone, data.copyOfRange(at, minOf(at + PIECE, data.size)), text + place(at)))
            moved()
        }
    }

    fun confirmStored() = confirm("stored")

    fun refuse() = confirm("refused")

    private fun confirm(how: String) = wire.send(byteArrayOf('k'.code.toByte()) + Crypto.seal(fromPhone, how.toByteArray(), transcript))

    companion object {
        /** Of the request. From 2 on the computer takes changes too. */
        const val VERSION = 2
        const val APP_VERSION = 1
        const val HOLD_VERSION = 1
        const val FILES_VERSION = 1
        /** The largest attachment, sealed. */
        const val FILE_LIMIT = 101L * 1024 * 1024
        private const val PIECE = 16384
        private const val LIMIT = 64L * 1024 * 1024
    }
}

/** A request to unlock that really comes from the paired computer. */
class UnlockRequest(private val wire: Wire, private val message: ByteArray, private val channelKey: ByteArray) {
    val number: String
    private val theirs: ByteArray

    init {
        theirs = checked(message, channelKey)
        number = Crypto.number(message, 4)
        wire.send(byteArrayOf('w'.code.toByte()))
    }

    fun answer(secret: ByteArray) {
        val keys = Crypto.newKeys()
        val own = Crypto.point(keys)
        val transcript = Crypto.sha256(UNLOCKING, message, own)
        // The channel key goes in with the one-time keys: only the paired
        // phone can answer, and what was recorded stays closed afterwards.
        val key = Crypto.derive(channelKey, Crypto.agree(keys, theirs), transcript)
        wire.send(byteArrayOf('u'.code.toByte()) + own + Crypto.seal(key, secret, transcript))
    }

    fun refuse() = wire.send(byteArrayOf('n'.code.toByte()))

    companion object {
        const val SIZE = 2 + Crypto.ID + Crypto.POINT + Crypto.NONCE + Crypto.HASH
        fun idOf(message: ByteArray, version: Int = 1): ByteArray {
            if (message.size != SIZE || message[1] != version.toByte()) throw ProtocolError("other version")
            return message.copyOfRange(2, 2 + Crypto.ID)
        }
    }
}
