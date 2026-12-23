package us.tonystone.agneta

import android.content.Context
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

// Other people, and the shared groups they get. A person is not a phone of
// one's own: the pairing has its own name, so its keys fit no talk that brings
// the vault, its files, an unlock or the app, and the people are kept apart
// from the computers and phones in Store. The one talk a person can have is
// the one here, and it reads and writes nothing but the files of the groups
// that are shared with that person.

private val SHARE = "Agneta share 1".toByteArray()
private const val SHARE_VERSION = 1
private const val LIST_LIMIT = 0xFFFF
private const val FILE_LIMIT = 64 * 1024 * 1024
private const val PIECE = 16384
private val GROUP_ID = Regex("[0-9a-f]{32}")
private val GROUP_KEY = Regex("[0-9a-fA-F]{64}")

private fun place(n: Int) = byteArrayOf((n shr 24).toByte(), (n shr 16).toByte(), (n shr 8).toByte(), n.toByte())

/** Whole messages of any size over a talk that has its keys, each bound to its place in the talk. */
private class ShareLine(private val wire: Wire, private val sendKey: ByteArray, private val readKey: ByteArray, private val transcript: ByteArray) {
    private var sent = 0
    private var read = 0

    fun send(data: ByteArray) {
        val bound = transcript + place(sent++)
        wire.send(Crypto.seal(sendKey, place(data.size) + Crypto.sha256(data), bound + "head".toByteArray()))
        for (at in data.indices step PIECE) wire.send(Crypto.seal(sendKey, data.copyOfRange(at, minOf(at + PIECE, data.size)), bound + place(at)))
    }

    fun receive(limit: Int): ByteArray {
        val bound = transcript + place(read++)
        val head = Crypto.open(readKey, wire.receive(), bound + "head".toByteArray())
        if (head.size != 4 + Crypto.HASH) throw ProtocolError("unexpected")
        val size = head.take(4).fold(0L) { sum, b -> sum * 256 + (b.toInt() and 255) }
        if (size > limit) throw ProtocolError("too big")
        val data = ByteArray(size.toInt())
        var filled = 0
        while (filled < data.size) {
            val piece = Crypto.open(readKey, wire.receive(0xFFFF), bound + place(filled))
            if (piece.isEmpty() || piece.size > data.size - filled) throw ProtocolError("bad length")
            piece.copyInto(data, filled)
            filled += piece.size
        }
        if (!MessageDigest.isEqual(head.copyOfRange(4, head.size), Crypto.sha256(data))) throw ProtocolError("changed on the way")
        return data
    }
}

/** The other person's Agneta is not open, so it cannot read or keep shared entries now. */
class NotOpenThere : IOException("not open there")

class People(private val context: Context) {
    private val prefs = context.getSharedPreferences("people", Context.MODE_PRIVATE)

    inner class Person(val mark: String) {
        val id: ByteArray = Base64.decode(prefs.getString(mark + "id", ""), Base64.NO_WRAP)
        val name: String get() = prefs.getString(mark + "name", "")!!
        val channelKey: ByteArray get() = Base64.decode(prefs.getString(mark + "channel", ""), Base64.NO_WRAP)
        /** Where their phone is called. */
        val address: String get() = prefs.getString(mark + "address", "")!!
        /** The IDs of the groups that are shared with them. */
        val groups: Set<String> get() = prefs.getStringSet(mark + "groups", emptySet())!!.toSet()
        /** Groups they are no longer to get, so that their phone does not bring them back. */
        val stopped: Set<String> get() = prefs.getStringSet(mark + "stopped", emptySet())!!.toSet()
        /** When the two last had the same, or 0. */
        val syncedAt: Long get() = prefs.getLong(mark + "at", 0L)

        fun shares(group: Group) = group.id in groups

        /** What they had of a group after the last sync: the ID of each entry to when it was changed. Null before the first. */
        fun had(group: String): Map<String, String>? = prefs.getString(mark + "had." + group, null)?.let { text ->
            JSONObject(text).let { o -> o.keys().asSequence().associateWith(o::getString) }
        }

        /** How many entries were added, changed or removed in the groups they get, since they last got them. */
        fun waiting(entries: List<Entry>): Int = groups.sumOf { group ->
            val now = entries.filter { it.shared == group }.associate { it.id to it.modified + it.deleted }
            val had = had(group) ?: return@sumOf maxOf(1, now.size)
            now.count { had[it.key] != it.value } + had.keys.count { it !in now }
        }
    }

    val all: List<Person> get() = prefs.all.keys.filter { it.endsWith(".id") }.map { Person(it.removeSuffix("id")) }.sortedBy { it.name.lowercase() }

    fun find(id: ByteArray): Person? = all.find { MessageDigest.isEqual(it.id, id) }

    fun save(name: String, id: ByteArray, channelKey: ByteArray, address: String): Person {
        val mark = find(id)?.mark ?: (id.joinToString("") { "%02x".format(it) } + ".")
        check(prefs.edit().putString(mark + "name", name).putString(mark + "id", Base64.encodeToString(id, Base64.NO_WRAP))
            .putString(mark + "channel", Base64.encodeToString(channelKey, Base64.NO_WRAP)).putString(mark + "address", address).commit())
        return Person(mark)
    }

    fun rename(person: Person, name: String) = check(prefs.edit().putString(person.mark + "name", name.trim().ifEmpty { person.name }).commit())

    fun forget(person: Person) {
        val edit = prefs.edit()
        prefs.all.keys.filter { it.startsWith(person.mark) }.forEach(edit::remove)
        check(edit.commit())
    }

    /** Shares a group with a person, or stops it. They keep what they have got. */
    fun share(person: Person, group: String, shared: Boolean) = check(prefs.edit()
        .putStringSet(person.mark + "groups", if (shared) person.groups + group else person.groups - group)
        .putStringSet(person.mark + "stopped", if (shared) person.stopped - group else person.stopped + group).commit())

    /** A group that is gone is with nobody. */
    fun dropGroup(group: String) = all.forEach { person ->
        prefs.edit().putStringSet(person.mark + "groups", person.groups - group).remove(person.mark + "had." + group).commit()
    }

    private fun synced(person: Person, group: Group, data: ByteArray) = prefs.edit()
        .putString(person.mark + "had." + group.id, JSONObject(Vault.groupState(group, data)).toString()).putLong(person.mark + "at", System.currentTimeMillis()).apply()

    private fun described(groups: List<Group>) = JSONArray().apply { groups.forEach { put(JSONObject().put("id", it.id).put("name", it.name).put("key", it.key)) } }

    private fun ids(list: JSONArray?) = (0 until (list?.length() ?: 0)).map { list!!.optString(it) }.toSet()

    /**
     * A group the other person offers. It is taken when they are not kept
     * from it here, and when a group this vault has already has the same
     * key, which they could not know otherwise. Null for one that is not taken.
     */
    private fun taken(person: Person, offer: JSONObject, mine: List<Group>): Group? {
        val id = offer.optString("id")
        val key = offer.optString("key")
        if (!GROUP_ID.matches(id) || !GROUP_KEY.matches(key) || id in person.stopped) return null
        val have = mine.find { it.id == id }
        if (have != null && !have.key.equals(key, true)) return null
        val name = offer.optString("name").filter { !it.isISOControl() }.take(60).ifBlank { "Shared" }
        if (have == null && !Vault.acceptGroup(context, id, name, key.lowercase())) return null
        share(person, id, true)
        return have ?: Group(id, name, key.lowercase(), false)
    }

    /**
     * Calls a person's phone and brings both to the same state of every group
     * the two share. Returns how many groups that were. On a thread of its own.
     */
    fun call(wire: Wire, person: Person): Int {
        val mine = Vault.groups
        val link = CallLink(wire, Called(person.id, person.channelKey), 'S', SHARE_VERSION, SHARE)
        if (!link.answer.contentEquals("ready".toByteArray())) throw NotOpenThere()
        val line = ShareLine(wire, link.fromCaller, link.fromPhone, link.transcript)
        val offered = mine.filter(person::shares)
        line.send(JSONObject().put("groups", described(offered)).toString().toByteArray())
        val reply = JSONObject(String(line.receive(LIST_LIMIT)))
        val notThere = ids(reply.optJSONArray("skip"))
        val extra = reply.optJSONArray("extra")
        val theirs = (0 until (extra?.length() ?: 0)).map { extra!!.getJSONObject(it) }.filter { o -> offered.none { it.id == o.optString("id") } }
        val more = theirs.mapNotNull { taken(person, it, mine) }
        line.send(JSONObject().put("skip", JSONArray(theirs.map { it.optString("id") } - more.map { it.id }.toSet())).toString().toByteArray())
        val both = offered.filter { it.id !in notThere } + more
        for (group in both) {
            line.send(Vault.groupData(group) ?: ByteArray(0))
            val back = line.receive(FILE_LIMIT)
            if (back.isNotEmpty()) {
                Vault.takeGroup(group, back)
                // what they have, not what is here: a change made meanwhile still waits
                synced(person, group, back)
            }
        }
        line.send("done".toByteArray())
        return both.size
    }

    /** The other side of call, for a phone that is called. */
    fun answer(wire: Wire, first: ByteArray) {
        val person = find(UnlockRequest.idOf(first, SHARE_VERSION)) ?: return wire.send(byteArrayOf('x'.code.toByte()))
        val channelKey = person.channelKey
        val theirs = checked(first, channelKey)
        val keys = Crypto.newKeys()
        val own = Crypto.point(keys)
        val transcript = Crypto.sha256(SHARE, first, own)
        val shared = Crypto.derive(channelKey, Crypto.agree(keys, theirs), transcript)
        val fromHere = Crypto.derive(transcript, shared, "from phone".toByteArray())
        val fromCaller = Crypto.derive(transcript, shared, "from computer".toByteArray())
        // the keys of the groups are in the vault, so it has to be open
        val isOpen = Vault.keyNow()?.also { it.fill(0) } != null
        wire.send(byteArrayOf('s'.code.toByte()) + own + Crypto.seal(fromHere, (if (isOpen) "ready" else "locked").toByteArray(), transcript))
        if (!isOpen) return
        val line = ShareLine(wire, fromHere, fromCaller, transcript)
        val mine = Vault.groups
        val list = JSONObject(String(line.receive(LIST_LIMIT))).optJSONArray("groups")
        val offers = (0 until (list?.length() ?: 0)).map { list!!.getJSONObject(it) }
        val took = offers.associateWith { taken(person, it, mine) }
        val extra = mine.filter { group -> person.shares(group) && offers.none { it.optString("id") == group.id } }
        line.send(JSONObject().put("skip", JSONArray(took.filterValues { it == null }.keys.map { it.optString("id") })).put("extra", described(extra)).toString().toByteArray())
        val refused = ids(JSONObject(String(line.receive(LIST_LIMIT))).optJSONArray("skip"))
        val both = took.values.filterNotNull() + extra.filter { it.id !in refused }
        val now = both.map { group ->
            val came = line.receive(FILE_LIMIT)
            val data = if (came.isEmpty()) Vault.groupData(group) ?: ByteArray(0) else Vault.takeGroup(group, came)
            line.send(data)
            group to data
        }
        if (!line.receive(16).contentEquals("done".toByteArray())) throw ProtocolError("unexpected")
        now.forEach { (group, data) -> if (data.isNotEmpty()) synced(person, group, data) }
        Talks.main.post { changed?.invoke() }
        Talks.changed()
        wire.waitForEnd()
    }

    companion object {
        /** What the last sync with each person came to, by their mark: "" for good, else words for the screen. */
        val notes = ConcurrentHashMap<String, String>()
        private val busy = AtomicBoolean()
        /** The screen that shows the people, to be drawn again. */
        @Volatile var changed: (() -> Unit)? = null

        /** A phone that waits for a person to connect it: gets the pairing, returns whether the numbers were the same. */
        @Volatile var waiting: ((Pairing) -> Boolean)? = null

        /** Syncs with one person. On the main thread; done gets words for the screen. */
        fun sync(context: Context, person: Person, done: (String) -> Unit) {
            if (Vault.entries == null) return done("Open your passwords first.")
            if (!busy.compareAndSet(false, true)) return done("A sync is going on already.")
            val app = context.applicationContext
            thread(name = "people") {
                val words = try {
                    val (line, wire) = PhoneSync.connect(app, person.address)
                    val count = line.use { People(app).call(wire, person) }
                    notes[person.mark] = ""
                    if (count == 0) "Nothing is shared with ${person.name} yet. Share a group with them first." else "${person.name} and you have the same now."
                } catch (_: NotOpenThere) {
                    "Agneta is not open on ${person.name}'s phone. Ask them to open their passwords, then try again."
                } catch (_: UnknownHere) {
                    "${person.name}'s phone no longer knows this one. Forget them here and connect again."
                } catch (e: VaultException) {
                    "The sync with ${person.name} stopped: ${e.message}"
                } catch (e: Exception) {
                    android.util.Log.i("Agneta", "sync with a person ended: $e")
                    "${person.name}'s phone did not answer. It has to be near, with Bluetooth on and Agneta open."
                }
                busy.set(false)
                if (!words.endsWith("now.")) notes[person.mark] = words
                Talks.changed()
                Talks.main.post { done(words) }
            }
        }

        /** The answering side of a person's pairing, from the listener. */
        fun pair(context: Context, wire: Wire, first: ByteArray, from: String) {
            val ask = waiting ?: return
            val pairing = Pairing(wire, first, android.os.Build.MODEL, PERSON_PAIRING)
            val sent = java.util.concurrent.CompletableFuture<Pair<ByteArray, ByteArray>>()
            thread(name = "person-pairing") { runCatching { pairing.receiveSecret() }.onSuccess(sent::complete).onFailure(sent::completeExceptionally) }
            if (!ask(pairing)) return
            // the secret that comes with the ID opens nothing and is not kept
            val (id, unused) = sent.get(120, java.util.concurrent.TimeUnit.SECONDS)
            unused.fill(0)
            People(context).save(pairing.computer, id, pairing.channelKey, from)
            pairing.confirmStored()
            Talks.main.post { paired?.invoke(id) }
            wire.waitForEnd()
        }

        /** Told on the phone that waited, once the person is kept. */
        @Volatile var paired: ((ByteArray) -> Unit)? = null
    }
}
