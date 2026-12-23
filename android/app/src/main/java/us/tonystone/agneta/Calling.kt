package us.tonystone.agneta

import java.security.MessageDigest

// A phone that calls another phone, the way a computer calls. It says what
// TPairing, SendVault and SyncFiles of phonelink.pas say, byte for byte, so the
// phone that answers needs to know nothing about who calls; what goes over is
// described there.

private val PAIRING = "Agneta pair 2".toByteArray()
private val VAULT = "Agneta vault 1".toByteArray()
private val FILES = "Agneta files 1".toByteArray()
private const val KEM_KEY = 1568
private const val PIECE = 16384

private fun place(n: Int) = byteArrayOf((n shr 24).toByte(), (n shr 16).toByte(), (n shr 8).toByte(), n.toByte())

private fun number(bytes: ByteArray, at: Int = 0) = (at until at + 4).fold(0L) { sum, i -> sum * 256 + (bytes[i].toInt() and 255) }

private fun letter(message: ByteArray, wanted: Char): ByteArray {
    if (message[0] != wanted.code.toByte()) throw ProtocolError("unexpected")
    return message.copyOfRange(1, message.size)
}

/** The phone that is called: what it knows this one by. */
class Called(val id: ByteArray, val channelKey: ByteArray)

/** One pairing, begun here. The steps have to be called in this order. */
class CallPairing @JvmOverloads constructor(private val wire: Wire, ownName: String, purpose: ByteArray = PAIRING, first: Char = 'P') {
    /** The name the other phone gave, for the screen. */
    val phone: String
    /** Six digits; the same on the other phone unless somebody sits in between. */
    val number: String
    lateinit var channelKey: ByteArray
        private set
    private val transcript: ByteArray
    private val curveSecret: ByteArray
    private val theirKey: ByteArray

    init {
        val keys = Crypto.newKeys()
        val name = ownName.toByteArray().let { it.copyOf(minOf(it.size, 60)) }
        val own = Crypto.point(keys) + Crypto.random(Crypto.NONCE)
        // a promise of what R shows: neither side picks its key after it saw the other's
        wire.send(byteArrayOf(first.code.toByte(), 2) + Crypto.sha256(purpose, own, name) + name)
        val answer = letter(wire.receive(2048), 'p')
        val part = Crypto.POINT + Crypto.NONCE + KEM_KEY
        if (answer.size < part) throw ProtocolError("unexpected")
        val theirs = answer.copyOf(part)
        val theirName = answer.copyOfRange(part, answer.size)
        theirKey = theirs.copyOfRange(Crypto.POINT + Crypto.NONCE, part)
        curveSecret = Crypto.agree(keys, theirs.copyOf(Crypto.POINT))
        wire.send(byteArrayOf('R'.code.toByte()) + own)
        transcript = Crypto.sha256(purpose, own, theirs, byteArrayOf(name.size.toByte()), name, theirName)
        number = Crypto.number(transcript, 6)
        phone = String(theirName).filter { !it.isISOControl() && it !in "<>&" }.take(60).trim().ifBlank { "phone" }
    }

    /**
     * Once the person said the numbers are the same. Returns when the other
     * phone has stored the secret, which waits for a finger there.
     */
    fun sendSecret(id: ByteArray, secret: ByteArray) {
        if (id.size != Crypto.ID || secret.size != Crypto.SECRET) throw ProtocolError("unexpected")
        val made = Vault.kemSend(theirKey)
        val sealed = made.copyOfRange(Crypto.SECRET, made.size)
        // from the curve and from ML-KEM: both would have to be broken
        val both = curveSecret + made.copyOf(Crypto.SECRET)
        made.fill(0)
        val bound = Crypto.sha256(transcript, sealed)
        wire.send(byteArrayOf('S'.code.toByte()) + sealed + Crypto.seal(Crypto.derive(bound, both, "from computer".toByteArray()), id + secret, bound))
        val stored = Crypto.open(Crypto.derive(bound, both, "from phone".toByteArray()), letter(wire.receive(), 'k'), bound)
        if (!stored.contentEquals("stored".toByteArray())) throw ProtocolError("not stored")
        channelKey = Crypto.derive(bound, both, "channel".toByteArray())
        both.fill(0)
    }
}

/** The phone that was called does not know this one, or not any more. */
class UnknownHere : java.io.IOException("not known there")

/** The beginning of every talk after the pairing: a request only this phone can make, and keys for this talk alone. */
internal class CallLink(val wire: Wire, called: Called, kind: Char, version: Int, text: ByteArray) {
    val transcript: ByteArray
    val fromPhone: ByteArray
    val fromCaller: ByteArray
    val answer: ByteArray

    init {
        val keys = Crypto.newKeys()
        val asked = byteArrayOf(kind.code.toByte(), version.toByte()) + called.id + Crypto.point(keys) + Crypto.random(Crypto.NONCE)
        val request = asked + Crypto.hmac(called.channelKey, "ask".toByteArray(), asked)
        wire.send(request)
        val reply = wire.receive(0xFFFF)
        if (reply[0] == 'x'.code.toByte()) throw UnknownHere()
        if (reply[0] != kind.lowercaseChar().code.toByte() || reply.size < 1 + Crypto.POINT) throw ProtocolError("unexpected")
        val theirs = reply.copyOfRange(1, 1 + Crypto.POINT)
        transcript = Crypto.sha256(text, request, theirs)
        val shared = Crypto.derive(called.channelKey, Crypto.agree(keys, theirs), transcript)
        fromPhone = Crypto.derive(transcript, shared, "from phone".toByteArray())
        fromCaller = Crypto.derive(transcript, shared, "from computer".toByteArray())
        answer = Crypto.open(fromPhone, reply.copyOfRange(1 + Crypto.POINT, reply.size), transcript)
    }

    fun say(kind: Char, plain: ByteArray, bound: ByteArray = transcript) = wire.send(byteArrayOf(kind.code.toByte()) + Crypto.seal(fromCaller, plain, bound))

    fun isStored() = Crypto.open(fromPhone, letter(wire.receive(), 'k'), transcript).contentEquals("stored".toByteArray())
}

object Calling {
    enum class Outcome { Sent, Same, NotWanted, Changes }

    /** theirs is the other phone's file with Changes. appVersion is the app there, and asksApp that a newer one was asked for on it. */
    class VaultCall(val outcome: Outcome, val theirs: ByteArray?, val appVersion: String, val asksApp: Boolean)

    /** The first version of the app that reads the vaults of now. */
    private const val FIRST_APP = "0.7.9"

    private fun isOlder(version: String, than: String): Boolean {
        val a = version.split('.').map { it.toIntOrNull() ?: 0 }
        val b = than.split('.').map { it.toIntOrNull() ?: 0 }
        for (i in 0 until maxOf(a.size, b.size)) {
            val x = a.getOrElse(i) { 0 }
            val y = b.getOrElse(i) { 0 }
            if (x != y) return x < y
        }
        return false
    }

    private const val LIMIT = 64L * 1024 * 1024

    /**
     * Brings the vault to the other phone. Nothing is sent when that one has
     * the same, or keeps no passwords. When it has another file than the one
     * with the hash merged, which is what this phone last knew it to have,
     * that file comes here instead: it is merged first, and another call sends
     * the result. With no vault here its file is asked for.
     */
    fun vault(wire: Wire, called: Called, vault: ByteArray?, merged: ByteArray?): VaultCall {
        val link = CallLink(wire, called, 'V', Delivery.VERSION, VAULT)
        if (link.answer.size < 1 + Crypto.HASH) throw ProtocolError("unexpected")
        val appVersion = String(link.answer, 1 + Crypto.HASH, link.answer.size - 1 - Crypto.HASH).filter { it.isDigit() || it == '.' }.take(20).ifEmpty { "0" }
        val theirHash = link.answer.copyOfRange(1, 1 + Crypto.HASH)
        // 0 not wanted, 1 wanted, 2 wanted and changed there
        val state = link.answer[0].toInt() and 3
        val asksApp = link.answer[0].toInt() and 4 != 0
        val hasNone = theirHash.all { it == 0.toByte() }
        if (vault == null && (state == 0 || hasNone)) throw ProtocolError("no passwords there")
        if (state == 0) return VaultCall(Outcome.NotWanted, null, appVersion, asksApp)
        if (vault != null && vault.size > LIMIT) throw ProtocolError("too big")
        if (vault != null && MessageDigest.isEqual(Crypto.sha256(vault), theirHash)) {
            if (state == 2) try {
                link.say('B', "have".toByteArray())
                link.isStored()
            } catch (e: java.io.IOException) {
                // an app from before 0.7.10 hangs up
                if (e is ProtocolError) throw e
            }
            return VaultCall(Outcome.Same, null, appVersion, asksApp)
        }
        // Changes of its own, or a copy this one does not follow: this file may
        // be an older one put back, so the two are merged before anything is sent.
        if (vault == null || !(hasNone || (merged != null && MessageDigest.isEqual(theirHash, merged)))) {
            link.say('G', "give".toByteArray())
            return VaultCall(Outcome.Changes, receiveFile(link), appVersion, asksApp)
        }
        if (isOlder(appVersion, FIRST_APP)) throw ProtocolError("app too old")
        link.say('D', place(vault.size) + Crypto.sha256(vault))
        for (at in vault.indices step PIECE)
            wire.send(Crypto.seal(link.fromCaller, vault.copyOfRange(at, minOf(at + PIECE, vault.size)), link.transcript + place(at)))
        if (!link.isStored()) throw ProtocolError("not stored")
        return VaultCall(Outcome.Sent, null, appVersion, asksApp)
    }

    private fun receiveFile(link: CallLink): ByteArray {
        val head = Crypto.open(link.fromPhone, letter(link.wire.receive(), 'D'), link.transcript)
        if (head.size != 4 + Crypto.HASH) throw ProtocolError("unexpected")
        val size = number(head)
        if (size > LIMIT) throw ProtocolError("too big")
        val data = ByteArray(size.toInt())
        var filled = 0
        while (filled < data.size) {
            val piece = Crypto.open(link.fromPhone, link.wire.receive(0xFFFF), link.transcript + place(filled))
            if (piece.isEmpty() || piece.size > data.size - filled) throw ProtocolError("bad length")
            piece.copyInto(data, filled)
            filled += piece.size
        }
        if (!MessageDigest.isEqual(head.copyOfRange(4, head.size), Crypto.sha256(data))) throw ProtocolError("changed on the way")
        return data
    }

    /** How many files went, and how many came and were kept. */
    class FilesCall(val sent: Int, val got: Int)

    /**
     * The files of attachments, once both have the same vault. named are the
     * IDs (16 bytes) of all files the vault names. isHere says whether one is
     * on this phone, read gives it, and keep takes one that came and says
     * whether it was good: only a file that opens with its key from the vault,
     * and is what the vault's hash says, may be kept. moved is called for
     * every piece, so a long talk is not taken for a dead one.
     */
    fun files(
        wire: Wire, called: Called, named: List<ByteArray>, isHere: (ByteArray) -> Boolean, read: (ByteArray) -> ByteArray,
        keep: (ByteArray, ByteArray) -> Boolean, moved: () -> Unit = {}
    ): FilesCall {
        val link = CallLink(wire, called, 'F', Delivery.FILES_VERSION, FILES)
        if (link.answer.size % Crypto.ID != 0) throw ProtocolError("unexpected")
        val theirs = (0 until link.answer.size step Crypto.ID).map { link.answer.copyOfRange(it, it + Crypto.ID).toList() }.toSet()
        // asked once for each, so that both lists come from the same look
        val here = named.filter(isHere).map { it.toList() }.toSet()
        val toSend = named.filter { it.toList() in here && it.toList() !in theirs }
        val wanted = named.filter { it.toList() !in here && it.toList() in theirs }
        link.say('L', (listOf(place(toSend.size), place(wanted.size)) + wanted + named).fold(ByteArray(0)) { all, part -> all + part },
            link.transcript + "list".toByteArray())
        fun text(what: String, n: Int) = link.transcript + what.toByteArray() + place(n)
        toSend.forEachIndexed { n, id ->
            val data = read(id)
            if (data.size > Delivery.FILE_LIMIT) throw ProtocolError("too big")
            link.say('D', place(data.size) + Crypto.sha256(data) + id, text("file", n))
            for (at in data.indices step PIECE) {
                wire.send(Crypto.seal(link.fromCaller, data.copyOfRange(at, minOf(at + PIECE, data.size)), text("part", n) + place(at)))
                moved()
            }
        }
        var got = 0
        wanted.forEachIndexed { n, id ->
            val head = Crypto.open(link.fromPhone, letter(wire.receive(), 'D'), text("file", n))
            if (head.size != 4 + Crypto.HASH + Crypto.ID || !MessageDigest.isEqual(head.copyOfRange(4 + Crypto.HASH, head.size), id))
                throw ProtocolError("unexpected")
            val size = number(head)
            if (size > Delivery.FILE_LIMIT) throw ProtocolError("too big")
            val data = ByteArray(size.toInt())
            var filled = 0
            while (filled < data.size) {
                val piece = Crypto.open(link.fromPhone, wire.receive(0xFFFF), text("part", n) + place(filled))
                if (piece.isEmpty() || piece.size > data.size - filled) throw ProtocolError("bad length")
                piece.copyInto(data, filled)
                filled += piece.size
                moved()
            }
            // empty when the other phone no longer has it
            if (data.isNotEmpty()) {
                if (!MessageDigest.isEqual(head.copyOfRange(4, 4 + Crypto.HASH), Crypto.sha256(data))) throw ProtocolError("changed on the way")
                if (keep(id, data)) got++
            }
        }
        if (!link.isStored()) throw ProtocolError("not stored")
        return FilesCall(toSend.size, got)
    }
}
