package us.tonystone.agneta

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Handler
import android.os.Looper
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.os.SystemClock
import android.system.ErrnoException
import android.system.Os
import android.system.OsConstants
import android.util.Base64
import org.json.JSONObject
import java.io.File
import java.io.FileOutputStream
import java.text.CollationKey
import java.text.Collator
import java.text.Normalizer
import java.time.Instant
import kotlin.concurrent.thread

/** Its text is for the screen. The library raises it by this name. */
open class VaultException(message: String) : Exception(message)

/** The password or the key does not open it. The library raises this one too. */
class WrongKeyException(message: String) : VaultException(message)

/** A value a field had before. */
class Earlier(val until: String, val field: String, val value: String)

/** A password from the generator, for a site, a program or nothing. */
class Made(val password: String, val site: String, val time: String)

/** KindKeys in vaultstore.pas. */
enum class Kind(val key: String, val title: String, val icon: Int) {
    Login("login", "login", R.drawable.ui_login), Note("note", "note", R.drawable.ui_note),
    Card("card", "bank card", R.drawable.ic_card), Person("person", "person", R.drawable.ic_person)
}

/** What paycards.pas says of a card number and its date. */
class CardFacts(val brand: String, val fits: Boolean, val grouped: String, val masked: String, val date: String, val shownDate: String, val isExpired: Boolean)

/** A file attached to an entry, as the vault describes it. Its key opens its file. */
data class Attached(val id: String, val name: String, val size: Long, val key: String, val sha256: String) {
    override fun toString() = name
}

/** A group of entries shared with other people: a vault file of its own, whose key the own vault keeps. */
class Group(val id: String, val name: String, val key: String, val mine: Boolean)

class Entry(
    val id: String, val kind: Kind, val favorite: Boolean, val name: String, val url: String, val user: String, val password: String,
    val codeSecret: String, val notes: String, val group: String, val extra: List<Pair<String, String>>, val attachments: List<Attached>,
    val programs: List<String>, val earlier: List<Earlier>, val created: String, val modified: String, val passwordSet: String,
    private val iconData: String, val deleted: String = "",
    /** What a card or a person has besides, by the names in the file. */
    val more: Map<String, String> = emptyMap(),
    /** A login's passkey as passkeys.pas writes it, or "". */
    val passkey: String = "",
    /** The ID of the shared group it is in, or "" for one of the own vault. */
    val shared: String = ""
) {
    val isNote get() = kind == Kind.Note
    val isLogin get() = kind == Kind.Login
    /** Null for what is no card. */
    val card: CardFacts? = if (kind == Kind.Card) Vault.card(more["cardnumber"] ?: "", more["expiry"] ?: "") else null
    val title = name.trim().ifEmpty { "Without a name" }
    /** The heading it stands under: a letter without its accent, or # for anything else. */
    val letter = Normalizer.normalize(title, Normalizer.Form.NFD).first().uppercaseChar().let { if (it.isLetter()) it.toString() else "#" }
    /** Of its web site, a small PNG the computer made. Null when there is none. */
    val icon: Bitmap? by lazy {
        if (iconData == "") null
        else runCatching { Base64.decode(iconData, Base64.DEFAULT).let { BitmapFactory.decodeByteArray(it, 0, it.size) } }.getOrNull()
    }
    private val nameInSearch = name.lowercase()
    /** Of a card number only the last digits, which are on the receipts too. */
    private val searchable = (listOf(name, url, user, group, notes, card?.masked ?: "", card?.brand ?: "") + more.filterKeys { it !in SECRET_FIELDS }.values)
        .joinToString("\n").lowercase()

    /** The line under its name in the lists. */
    val below: String get() = if (shared == "") ownBelow else "Shared in ${Vault.groups.find { it.id == shared }?.name ?: "a group"}" + ownBelow.let { if (it == "") "" else "  ·  $it" }

    private val ownBelow: String get() = when (kind) {
        Kind.Login -> user
        Kind.Note -> "Note"
        Kind.Card -> listOf(card?.masked ?: "", if (card?.isExpired == true) "expired" else "").filter { it != "" }.joinToString("  -  ").ifEmpty { "Bank card" }
        Kind.Person -> listOf(fullName(more::get).takeIf { it != title } ?: "", more["email"] ?: "", more["phone"] ?: "", more["city"] ?: "")
            .firstOrNull { it != "" } ?: "Person"
    }

    fun matches(words: List<String>) = words.all { it in searchable }

    /** For the order of hits: the name begins with it, has it, or it is somewhere else. */
    fun rank(words: List<String>) = when {
        words.isEmpty() || nameInSearch.startsWith(words[0]) && words.all { it in nameInSearch } -> 0
        words.all { it in nameInSearch } -> 1
        else -> 2
    }
}

/**
 * The vault, sealed as it lies on a computer's disk, and the entries while it
 * is open. It may be the only copy there is. The library is the desktop's own code; see
 * vault/agnetavault.lpr.
 */
object Vault {
    /** Choices.load sets the one chosen. */
    var lockAfter = 60_000L

    init {
        System.loadLibrary("agnetavault")
    }

    private external fun keyWithSecret(file: ByteArray, id: ByteArray, secret: ByteArray): ByteArray
    private external fun keyWithPassword(file: ByteArray, password: ByteArray): ByteArray
    private external fun open(file: ByteArray, key: ByteArray): ByteArray
    private external fun changed(file: ByteArray, key: ByteArray, change: ByteArray): ByteArray
    private external fun withComputer(file: ByteArray, key: ByteArray, id: ByteArray, secret: ByteArray): ByteArray
    private external fun newVault(password: ByteArray): ByteArray
    private external fun withMaster(file: ByteArray, key: ByteArray, password: ByteArray): ByteArray
    private external fun withWords(file: ByteArray, key: ByteArray, entropy: ByteArray?): ByteArray
    private external fun wordsOf(entropy: ByteArray): ByteArray
    private external fun wholeWord(word: ByteArray): ByteArray
    private external fun keyWithWords(file: ByteArray, text: ByteArray): ByteArray
    private external fun lockMark(file: ByteArray): ByteArray
    private external fun strength(password: ByteArray): ByteArray
    private external fun newPassword(length: Int, choices: Int, symbols: ByteArray): ByteArray
    private external fun audit(file: ByteArray, key: ByteArray, days: Int): ByteArray
    private external fun scanCodes(gray: ByteArray, width: Int, height: Int): ByteArray
    private external fun exportFacts(export: ByteArray): ByteArray
    private external fun withExport(file: ByteArray, key: ByteArray, export: ByteArray, decode: Boolean): ByteArray
    private external fun code(secret: ByteArray, time: Long): ByteArray
    private external fun cardFacts(number: ByteArray, date: ByteArray): ByteArray
    private external fun score(page: ByteArray, saved: ByteArray): Int
    private external fun kemPublic(seed: ByteArray): ByteArray
    private external fun kemReceive(seed: ByteArray, sealed: ByteArray): ByteArray
    private external fun kemSendTo(key: ByteArray): ByteArray
    private external fun merged(file: ByteArray, key: ByteArray, theirs: ByteArray, own: ByteArray): ByteArray
    private external fun shared(what: Int, file: ByteArray, key: ByteArray, text: ByteArray, other: ByteArray, otherKey: ByteArray): ByteArray
    private external fun passkeyNew(site: ByteArray, user: ByteArray, algorithms: ByteArray, verified: Boolean): ByteArray
    private external fun passkeySign(line: ByteArray, hash: ByteArray, verified: Boolean): ByteArray
    private external fun passkeyFits(site: ByteArray, host: ByteArray): Int
    private external fun securityKeys(file: ByteArray): Int
    private external fun keyWithSecurityKey(file: ByteArray, pin: ByteArray, card: KeyCard): ByteArray
    private external fun sealFile(data: ByteArray, key: ByteArray, id: ByteArray): ByteArray
    private external fun openFile(blob: ByteArray, key: ByteArray, id: ByteArray): ByteArray

    /** See passkeys.pas. The line for the entry, then the credential ID, authenticator data, attestation object, public key and algorithm. */
    @Synchronized fun newPasskey(site: String, user: ByteArray, algorithms: List<Int>, verified: Boolean) =
        String(passkeyNew(site.toByteArray(), user, algorithms.joinToString(",").toByteArray(), verified)).split('\n')
    /** The site, then the credential ID, user handle, authenticator data and signature. */
    @Synchronized fun signWithPasskey(line: String, hash: ByteArray, verified: Boolean): List<String> =
        line.toByteArray().let { bytes -> try { String(passkeySign(bytes, hash, verified)).split('\n') } finally { bytes.fill(0) } }
    /** Whether a page of host may use the passkeys of site. */
    @Synchronized fun passkeyFitsHost(site: String, host: String) = passkeyFits(site.toByteArray(), host.toByteArray()) == 1

    /** For the pairing; quantumkeys.pas says more. */
    @Synchronized fun kemKey(seed: ByteArray) = kemPublic(seed)
    @Synchronized fun kemSecret(seed: ByteArray, sealed: ByteArray) = kemReceive(seed, sealed)
    /** For a phone that calls: the shared secret (32 bytes), then what the other phone gets. */
    @Synchronized fun kemSend(key: ByteArray) = kemSendTo(key)

    /** What merging did: nothing, as theirs had nothing new; a new file; or their file as it came, which has all of ours. */
    enum class Merge { Ours, New, Theirs }

    /**
     * The sealed vault with the changes of another copy of it in it. own are
     * the IDs of the phones this one connected. Throws WrongKeyException for
     * one with another master password, and VaultException for another vault.
     */
    @Synchronized
    fun mergedWith(file: ByteArray, key: ByteArray, theirs: ByteArray, own: List<ByteArray>): Pair<Merge, ByteArray> =
        merged(file, key, theirs, own.fold(ByteArray(0)) { all, id -> all + id }).let { Merge.values()[it[0].toInt()] to it.copyOfRange(1, it.size) }

    /** 3 the same host, 2 one is below the other, 1 the same owner, 0 another site; sitematch.pas has the rules. */
    @Synchronized fun siteScore(page: String, saved: String) = if (saved.isBlank()) 0 else score(page.toByteArray(), saved.toByteArray())

    /** The number and the date in any way of writing them. */
    @Synchronized
    fun card(number: String, date: String): CardFacts = String(cardFacts(number.toByteArray(), date.toByteArray())).split('\n')
        .let { CardFacts(it[0], it[1] == "1", it[2], it[3], it[4], it[5], it[6] == "1") }

    private val main = Handler(Looper.getMainLooper())
    private val lockLater = Runnable { lock() }
    private var leftAt = 0L
    private val files = Any()
    /** Counts the times the file was read while open, so that a slow one does not bring older entries back. */
    private var reads = 0
    private var shownRead = 0

    /** On the main thread. */
    private fun take(read: Int, opened: Opened) {
        if (read < shownRead) return
        shownRead = read
        entries = opened.entries
        trash = opened.trash
        revision = opened.revision
        made = opened.made
        groups = opened.groups
    }

    /** Goes up with each lock. What was begun before that does not open it anymore. */
    var round = 0
        private set
    /** Goes up with each try to open it. Only the last one counts. */
    var tries = 0
    /** Takes what is on the screen away. */
    val onLock = mutableSetOf<() -> Unit>()
    val onOpen = mutableSetOf<() -> Unit>()
    /** The time of the file the entries were read from. */
    var readAt = 0L

    /** Null while it is locked. Used on the main thread. */
    var entries: List<Entry>? = null
        private set
    /** What is in the trash, the last one deleted first. There as long as the entries are. */
    var trash: List<Entry> = emptyList()
        private set
    /** What the generator made, the newest first. There as long as the entries are. */
    var made: List<Made> = emptyList()
        private set
    /** Of the file they came from. The computer shows the same when it has the same. */
    var revision = ""
        private set
    /** The shared groups this vault has the keys of. Their entries are among entries, each with the group's ID. */
    @Volatile var groups: List<Group> = emptyList()
        private set
    /** Opens the file again for changes. There as long as the entries are. */
    private var key: ByteArray? = null

    private fun file(context: Context) = File(context.filesDir, "vault.agneta")
    private fun previous(context: Context) = File(context.filesDir, "vault.previous")
    private fun offer(context: Context) = File(context.filesDir, "vault.offered")
    private fun prefs(context: Context) = context.getSharedPreferences("vault", Context.MODE_PRIVATE)

    // The files of attachments, each sealed with its own key from the vault,
    // the same as in vaultattachments on the computer.
    private fun fileDir(context: Context) = File(context.filesDir, "vaultattachments")
    private val FILE_NAME = Regex("[0-9a-f]{32}\\.attachment")
    private fun fileOf(context: Context, id: String): File {
        if (!Regex("[0-9a-f]{32}").matches(id)) throw VaultException("Bad attachment name in the vault.")
        return File(fileDir(context), "$id.attachment")
    }

    /** The IDs of the files here. */
    fun fileIds(context: Context): List<ByteArray> =
        fileDir(context).listFiles()?.filter { FILE_NAME.matches(it.name) }?.map { hexBytes(it.name.take(32)) } ?: emptyList()

    fun hasFile(context: Context, attached: Attached) = runCatching { fileOf(context, attached.id).isFile }.getOrDefault(false)

    /** From the computer: written whole before it has its name. */
    fun keepFile(context: Context, id: ByteArray, data: ByteArray) = synchronized(files) {
        fileDir(context).mkdirs()
        replace(fileOf(context, hex(id)), data)
    }

    /** For the computer; empty when it is not here. */
    fun fileData(context: Context, id: ByteArray): ByteArray = runCatching { fileOf(context, hex(id)).readBytes() }.getOrDefault(ByteArray(0))

    /** A file the vault no longer names stays as long as on the computer, for older copies of the vault. */
    fun dropOldFiles(context: Context, named: List<ByteArray>) = synchronized(files) {
        val keep = named.map(::hex).toSet()
        val before = System.currentTimeMillis() - DEAD_FILE_DAYS * 86_400_000L
        fileDir(context).listFiles()?.filter { FILE_NAME.matches(it.name) && it.name.take(32) !in keep && it.lastModified() < before }?.forEach { it.delete() }
        // what a sync left half written
        fileDir(context).listFiles()?.filter { it.name.endsWith(".new") && it.lastModified() < System.currentTimeMillis() - 86_400_000L }?.forEach { it.delete() }
    }

    /** What is in the file; throws when it is not on this phone or is damaged. Not on the main thread. */
    fun openAttached(context: Context, attached: Attached): ByteArray {
        val file = fileOf(context, attached.id)
        if (!file.isFile) throw VaultException("This file is not on this phone yet. It comes with the next sync with the device it was added on.")
        val key = hexBytes(attached.key)
        try {
            val plain = synchronized(this) { openFile(file.readBytes(), key, attached.id.toByteArray()) }
            try {
                if (hex(Crypto.sha256(plain)) != attached.sha256.lowercase()) throw VaultException("The file for \"${attached.name}\" is damaged.")
                return plain
            } catch (problem: Throwable) {
                plain.fill(0)
                throw problem
            }
        } finally {
            key.fill(0)
        }
    }

    /**
     * Seals a file with a key of its own and adds it to the entry; it goes to
     * the computer with the next sync. On the main thread; done as for change.
     */
    fun attach(context: Context, entryId: String, name: String, data: ByteArray, done: (String?) -> Unit) {
        if (data.size > MOST_FILE_BYTES) return done("The file is larger than 100 MB.")
        // the files lie with the own vault and do not go to other people yet
        if (entries.orEmpty().any { it.id == entryId && it.shared != "" }) return done("A shared entry cannot have attached files yet.")
        val id = newId()
        val fileKey = Crypto.random(32)
        val blob = runCatching { synchronized(this) { sealFile(data, fileKey, id.toByteArray()) } }.getOrElse { fileKey.fill(0); return done(it.message) }
        val description = JSONObject().put("id", id).put("name", name).put("key", hex(fileKey)).put("sha256", hex(Crypto.sha256(data))).put("size", data.size.toLong())
        fileKey.fill(0)
        runCatching { keepFile(context, hexBytes(id), blob) }.onFailure { return done("The file could not be saved: ${it.message}") }
        change(context, JSONObject().put("id", entryId).put("attach", description)) { problem ->
            if (problem != null) runCatching { fileOf(context, id).delete() }
            done(problem)
        }
    }

    private fun hex(data: ByteArray) = data.joinToString("") { "%02x".format(it) }
    private fun hexBytes(text: String) = ByteArray(text.length / 2) { text.substring(it * 2, it * 2 + 2).toInt(16).toByte() }

    fun exists(context: Context) = file(context).isFile
    fun receivedAt(context: Context) = file(context).lastModified()
    fun sealed(context: Context): ByteArray? = synchronized(files) { runCatching { file(context).readBytes() }.getOrNull() }

    fun isWanted(context: Context) = prefs(context).getBoolean("wanted", false)
    fun setWanted(context: Context, value: Boolean) = check(prefs(context).edit().putBoolean("wanted", value).commit())

    private fun hash(data: ByteArray?) = data?.let { Base64.encodeToString(Crypto.sha256(it), Base64.NO_WRAP) } ?: ""

    /** Under "came" and the mark of a computer is what it last had. */
    private fun cameTo(context: Context, computer: Store.Computer) = prefs(context).getString("came" + computer.mark, "")

    /** Something was changed on the phone that no computer has yet. */
    fun isChanged(context: Context): Boolean = synchronized(files) {
        val now = hash(sealed(context))
        now != "" && Store(context).others.none { cameTo(context, it) == now }
    }

    /** No computer that is connected ever had this vault, so this may be all there is of it. */
    fun isOnlyHere(context: Context): Boolean = exists(context) && Store(context).others.all { cameTo(context, it) == "" }

    /** The computer fetched this very file and did not bring it back merged: the two may be different vaults. */
    fun isLeftLying(context: Context, computer: Store.Computer): Boolean = synchronized(files) {
        val now = hash(sealed(context))
        now != "" && prefs(context).getString("gave" + computer.mark, "") == now && cameTo(context, computer) != now
    }

    /** The SHA-256 of the file a phone that is called was last known to have, or null. */
    fun lastAt(context: Context, phone: Store.Computer): ByteArray? =
        cameTo(context, phone)?.takeIf { it != "" }?.let { Base64.decode(it, Base64.NO_WRAP) }

    /** The file and what the phone last had, from the same moment: a talk that comes in changes both together. */
    fun sealedAndLast(context: Context, phone: Store.Computer): Pair<ByteArray?, ByteArray?> = synchronized(files) { sealed(context) to lastAt(context, phone) }

    fun forgetCame(context: Context, computer: Store.Computer) =
        prefs(context).edit().remove("came" + computer.mark).remove("gave" + computer.mark).apply()

    fun markGiven(context: Context, computer: Store.Computer, data: ByteArray) =
        prefs(context).edit().putString("gave" + computer.mark, hash(data)).apply()

    // copies that were saved by hand

    /** A copy of this file was saved, or nothing was changed since. */
    fun isSaved(context: Context): Boolean = synchronized(files) { prefs(context).getString("saved", "") == hash(sealed(context)) }

    fun markSaved(context: Context, data: ByteArray) =
        prefs(context).edit().putString("saved", hash(data)).putLong("reminded", System.currentTimeMillis()).apply()

    fun remindLater(context: Context) = prefs(context).edit().putLong("reminded", System.currentTimeMillis()).apply()

    /** The phone is lost one day, and everything in it would be too. */
    fun needsCopy(context: Context): Boolean = Store(context).others.isEmpty() && !entries.isNullOrEmpty() && !isSaved(context) &&
        System.currentTimeMillis() - prefs(context).getLong("reminded", 0L) !in 0L..7 * 86_400_000L

    /** It is another file than this computer last had: changed here, or by another computer. */
    fun isNewsFor(context: Context, computer: Store.Computer): Boolean = synchronized(files) {
        exists(context) && hash(sealed(context)) != cameTo(context, computer)
    }

    /** The computer has the file with this content now. */
    fun markCame(context: Context, computer: Store.Computer, data: ByteArray) =
        check(prefs(context).edit().putString("came" + computer.mark, hash(data)).commit())

    enum class Kept { Yes, No, Offered }

    /**
     * Keeps what the computer sent in place of the file it knew of. No when
     * that was changed or removed meanwhile, or the phone paired anew. Another
     * vault never takes the place of what only the phone has: it is put aside
     * as an offer, and the person is asked.
     */
    fun keep(context: Context, data: ByteArray, known: ByteArray?, computer: Store.Computer, stillRight: () -> Boolean): Kept = synchronized(files) {
        if (data.size < 64 || String(data, 0, 6) != "AGNETA") throw ProtocolError("not a vault")
        if (!isWanted(context) || !stillRight() || hash(sealed(context)) != hash(known)) return Kept.No
        if (known != null && hash(known) != cameTo(context, computer)) {
            val mark = markOf(data)
            if (mark != markOf(known)) {
                if (mark != prefs(context).getString("declined", "")) {
                    replace(offer(context), data)
                    check(prefs(context).edit().putString("offeredby", computer.mark).commit())
                }
                return Kept.Offered
            }
        }
        write(context, data)
        markCame(context, computer, data)
        dropOffer(context)
        Kept.Yes
    }

    @Synchronized
    private fun markOf(data: ByteArray) = String(lockMark(data))

    /** The computer or phone whose vault waits for an answer, or null. A phone that was connected from here can send one too. */
    fun offeredBy(context: Context): Store.Computer? {
        if (!offer(context).isFile) return null
        val mark = prefs(context).getString("offeredby", "")
        return Store(context).others.find { it.mark == mark }
    }

    private fun dropOffer(context: Context) {
        offer(context).delete()
        prefs(context).edit().remove("offeredby").commit()
    }

    /** The vault here stays, and this computer's is not offered again. Not on the main thread. */
    fun declineOffer(context: Context) = synchronized(files) {
        val mark = runCatching { markOf(offer(context).readBytes()) }.getOrDefault("")
        prefs(context).edit().putString("declined", mark).commit()
        dropOffer(context)
    }

    /** The person wants the one of the computer. Not on the main thread, and it has to be locked afterwards. */
    fun takeOffer(context: Context) = synchronized(files) {
        val computer = offeredBy(context) ?: throw VaultException("That vault is no longer offered.")
        val data = offer(context).readBytes()
        write(context, data)
        markCame(context, computer, data)
        dropOffer(context)
    }

    private fun write(context: Context, data: ByteArray) {
        val file = file(context)
        // the one before stays beside it, in case a computer sent something wrong
        if (file.isFile) runCatching { replace(previous(context), file.readBytes()) }
        replace(file, data)
    }

    /** Only a file that opens with the key takes the place of the one that is there. */
    private fun writeChecked(context: Context, data: ByteArray, key: ByteArray): Opened = readWithKey(data, key).also { write(context, data) }

    /**
     * Written beside it, forced to the disk and read back before it takes the
     * place: whatever goes wrong, the file that was there still is.
     */
    private fun replace(file: File, data: ByteArray) {
        val fresh = File(file.path + ".new")
        try {
            FileOutputStream(fresh).use {
                it.write(data)
                it.fd.sync()
            }
            if (!fresh.readBytes().contentEquals(data)) throw VaultException("What was written to the phone's storage is not the same.")
            Os.rename(fresh.path, file.path)
        } catch (e: Exception) {
            fresh.delete()
            val errno = generateSequence<Throwable>(e) { it.cause }.filterIsInstance<ErrnoException>().firstOrNull()?.errno
            throw if (errno == OsConstants.ENOSPC || errno == OsConstants.EDQUOT) VaultException("The phone's storage is full.") else e
        }
        // the new name too, should the battery go now
        runCatching {
            val folder = Os.open(file.parent, OsConstants.O_RDONLY, 0)
            try {
                Os.fsync(folder)
            } finally {
                Os.close(folder)
            }
        }
    }

    // a vault without a computer; all of these belong on a thread of their own

    /** The key and the file, which is not kept yet. */
    private fun apart(both: ByteArray): Pair<ByteArray, ByteArray> = (both.copyOf(KEY_SIZE) to both.copyOfRange(KEY_SIZE, both.size)).also { both.fill(0) }

    private fun begin(context: Context, data: ByteArray) = synchronized(files) {
        if (exists(context)) throw VaultException("There is a vault on this phone already.")
        write(context, data)
        setWanted(context, true)
    }

    /** A new vault with nothing in it. Never in the place of another. */
    fun create(context: Context, password: String): Opened {
        if (exists(context)) throw VaultException("There is a vault on this phone already.")
        val (key, data) = password.inBytes { bytes -> synchronized(this) { apart(newVault(bytes)) } }
        begin(context, data)
        return readWithKey(data, key)
    }

    /** A copy that was saved before. It stays locked. Never in the place of another. */
    fun bring(context: Context, data: ByteArray) {
        // raises when it is none, or one of a newer Agneta
        markOf(data)
        begin(context, data)
    }

    /** The key of the vault, which the caller wipes. Raises WrongKeyException. */
    fun keyWith(context: Context, password: String): ByteArray {
        val data = sealedOrRaise(context)
        return password.inBytes { synchronized(this) { keyWithPassword(data, it) } }
    }

    fun keyWithRecoveryWords(context: Context, words: String): ByteArray {
        val data = sealedOrRaise(context)
        return words.inBytes { synchronized(this) { keyWithWords(data, it) } }
    }

    /** A new master password and a new key. Nothing else opens the vault afterwards. */
    fun changeMaster(context: Context, key: ByteArray, password: String): Opened {
        val old = sealedOrRaise(context)
        // it takes seconds, and the screens look at the file meanwhile
        val (fresh, data) = password.inBytes { bytes -> synchronized(this) { apart(withMaster(old, key, bytes)) } }
        val opened = readWithKey(data, fresh)
        synchronized(files) {
            if (!sealed(context).contentEquals(old)) throw VaultException("A sync came in at the same moment. Try again.")
            write(context, data)
        }
        return opened
    }

    /** The words of this entropy open it from now on, or none for null. */
    fun setWords(context: Context, key: ByteArray, entropy: ByteArray?) = synchronized(files) {
        writeChecked(context, synchronized(this) { withWords(sealedOrRaise(context), key, entropy) }, key)
        Unit
    }

    @Synchronized
    fun recoveryWords(entropy: ByteArray): List<String> = String(wordsOf(entropy)).split(' ')

    /** The word of the list for one, or for its first four letters, or "". */
    @Synchronized
    fun recoveryWord(typed: String) = String(wholeWord(typed.toByteArray()))

    /** When the recovery words were made, or null without any. recoverywords.pas says how it stands in the open part. */
    fun wordsMade(context: Context): Instant? {
        val data = sealed(context) ?: return null
        val start = String(data, 0, minOf(data.size, 8192), Charsets.ISO_8859_1)
        val newest = Regex("Agneta recovery words ([0-9T:.-]{23}Z)( none)?").findAll(start).maxByOrNull { it.value } ?: return null
        return if (newest.groupValues[2] != "") null else runCatching { Instant.parse(newest.groupValues[1]) }.getOrNull()
    }

    /** Of a password: 0 to 100, the word for it, the power of two, and how long guessing takes with Agneta and without. */
    class Strength(val score: Int, val label: String, val bits: Int, val time: String, val plainTime: String)

    @Synchronized
    fun strengthOf(password: String): Strength = String(password.inBytes { strength(it) }).split('\n').let { Strength(it[0].toInt(), it[1], it[2].toInt(), it[3], it[4]) }

    private fun sealedOrRaise(context: Context) = sealed(context) ?: throw VaultException("The vault file cannot be read.")

    private inline fun <T> String.inBytes(use: (ByteArray) -> T): T {
        val bytes = toByteArray()
        try {
            return use(bytes)
        } finally {
            bytes.fill(0)
        }
    }

    private const val KEY_SIZE = 32

    fun remove(context: Context) {
        lock()
        synchronized(files) {
            setWanted(context, false)
            file(context).delete()
            previous(context).delete()
            offer(context).delete()
            // the shared groups and the people go with the vault that had their keys
            File(context.filesDir, "shared").listFiles()?.filter { it.name.endsWith(".agneta") || it.name.endsWith(".new") }?.forEach { it.delete() }
            context.getSharedPreferences("people", Context.MODE_PRIVATE).edit().clear().commit()
            prefs(context).edit().clear().commit()
            Store(context).run { forgetOwn(); fingerOff = false }
        }
    }

    /** The entries with the key they were opened with. */
    class Opened(val entries: List<Entry>, val trash: List<Entry>, val key: ByteArray, val revision: String, val made: List<Made>, val groups: List<Group> = emptyList())

    /** A copy of the key while the passwords are open, else null. */
    fun keyNow(): ByteArray? = key?.copyOf()

    /** The key from what one computer was given. On a thread of its own. */
    @Synchronized
    fun keyFor(data: ByteArray, id: ByteArray, secret: ByteArray): ByteArray = keyWithSecret(data, id, secret)

    /**
     * Lets one more computer open the file, with the secret it gave at the
     * pairing; the computers that fetch it get the same. On a thread of its own.
     */
    fun addComputer(context: Context, key: ByteArray, id: ByteArray, secret: ByteArray) = synchronized(files) {
        val now = sealedOrRaise(context)
        writeChecked(context, synchronized(this) { withComputer(now, key, id, secret) }, key)
        Unit
    }

    /**
     * Brings in what another phone changed in its copy, and returns the file
     * as it is afterwards. key is wiped. Throws WrongKeyException when that
     * copy has another master password, and VaultException for another vault.
     * On a thread of its own.
     */
    fun takeChanges(context: Context, key: ByteArray, theirs: ByteArray, own: List<ByteArray>): ByteArray {
        val before = round
        try {
            synchronized(files) {
                val old = sealedOrRaise(context)
                val (how, data) = mergedWith(old, key, theirs, own)
                if (how == Merge.Ours) return old
                val opened = writeChecked(context, data, key.copyOf())
                opened.key.fill(0)
                val read = ++reads
                main.post {
                    if (before == round && entries != null) take(read, opened)
                    Talks.vaultArrived?.invoke()
                }
                return data
            }
        } finally {
            key.fill(0)
        }
    }

    /** The files the vault names, in the trash too. On a thread of its own. */
    fun attachedIn(data: ByteArray, key: ByteArray): List<Attached> =
        readWithKey(data, key.copyOf()).let { opened -> opened.key.fill(0); (opened.entries + opened.trash).flatMap { it.attachments } }

    /** A file another phone sent: kept only when it opens with its key from the vault and is what the vault says. */
    fun keepChecked(context: Context, attached: Attached, data: ByteArray): Boolean {
        val key = hexBytes(attached.key)
        try {
            val plain = synchronized(this) { openFile(data, key, attached.id.toByteArray()) }
            val good = hex(Crypto.sha256(plain)) == attached.sha256.lowercase()
            plain.fill(0)
            if (good) keepFile(context, hexBytes(attached.id), data)
            return good
        } catch (_: VaultException) {
            return false
        } finally {
            key.fill(0)
        }
    }

    /** These take a moment and belong on a thread of their own. */
    @Synchronized
    fun readWithSecret(data: ByteArray, id: ByteArray, secret: ByteArray) = readWithKey(data, keyWithSecret(data, id, secret))

    @Synchronized
    fun readWithPassword(data: ByteArray, password: String): Opened = readWithKey(data, password.inBytes { keyWithPassword(data, it) })

    /** With a security key held to the phone; pin is empty for a key without one. */
    @Synchronized
    fun readWithSecurityKey(data: ByteArray, pin: String, card: KeyCard): Opened = readWithKey(data, pin.inBytes { keyWithSecurityKey(data, it, card) })

    /** How many security keys open the vault here, and whether one wants its PIN; null for none. */
    fun securityKeys(context: Context): Pair<Int, Boolean>? {
        val data = sealed(context) ?: return null
        val facts = runCatching { synchronized(this) { securityKeys(data) } }.getOrDefault(0)
        return if (facts < 2) null else (facts / 2) to (facts and 1 == 1)
    }

    /**
     * Changes one entry and saves the file; the computer fetches it later. The
     * object has the "id" and the values to change, by the names they have in
     * the vault: name, url, username, password, totp, notes, group, favorite.
     * A card and a person have those of CARD_FIELDS and PERSON_FIELDS too.
     * "new" to true makes an entry with the ID from newId(), and "kind" is the
     * key of a Kind then. "trash" moves it to the trash, or back with false.
     * "purge" to true takes it out of the trash for good, or all of the own vault's when "id" is "".
     * Without an "id", "made" keeps a password of the generator, "madefor" a site,
     * and "dropmade" forgets one.
     * "program" adds a key from Apps.key(), "dropprogram" takes one away. Call it
     * on the main thread; done gets a text for the screen, or null when it is
     * saved and entries has the change.
     */
    fun change(context: Context, change: JSONObject, done: (String?) -> Unit) {
        val mine = key?.copyOf() ?: return done("The vault is locked.")
        val before = round
        val id = change.optString("id")
        // an entry of a shared group is changed in that group's file
        val group = (entries.orEmpty() + trash).find { it.id == id }?.shared?.let { of -> groups.find { it.id == of } }
        // Emptying the trash leaves that of the shared groups alone: what is
        // deleted for good there is gone for everybody in the group, so those go one at a time.
        thread(name = "change") {
            val result = runCatching {
                synchronized(files) {
                    val opened = if (group != null) {
                        changeGroup(group, change)
                        readWithKey(sealedOrRaise(context), mine)
                    } else {
                        writeChecked(context, sealChanged(sealedOrRaise(context), mine, change), mine)
                    }
                    ++reads to opened
                }
            }
            main.post {
                if (before == round) result.onSuccess { (read, opened) -> take(read, opened) }
                if (result.isSuccess) Talks.tellAll("changed")
                mine.fill(0)
                done(result.exceptionOrNull()?.let { it.message ?: "The change could not be saved." })
            }
        }
    }

    // Shared groups. Each is a file of its own in "shared", which opens with
    // the key the own vault keeps for it. Nothing of the own vault is in it but
    // the entries that were moved there; vaultstore.pas says more.

    private val GROUP_ID = Regex("[0-9a-f]{32}")

    private fun groupFile(id: String): File {
        if (!GROUP_ID.matches(id)) throw VaultException("Bad name of a shared group.")
        val context = Talks.app ?: throw VaultException("Agneta is not ready yet.")
        return File(File(context.filesDir, "shared").apply { mkdirs() }, "$id.agneta")
    }

    /** Only a file that opens with the group's key, and is that group's, takes the place of the one that is there. */
    private fun writeGroup(group: Group, data: ByteArray) {
        val read = synchronized(this) { read(open(data, hexBytes(group.key)), group.id) }
        if (read.id != group.id || !read.isShared) throw VaultException("That is not the file of this shared group.")
        replace(groupFile(group.id), data)
    }

    private fun changeGroup(group: Group, change: JSONObject) =
        writeGroup(group, sealChanged(groupFile(group.id).readBytes(), hexBytes(group.key), change))

    private fun twoFiles(both: ByteArray): Pair<ByteArray, ByteArray> {
        val size = both.take(4).fold(0) { sum, b -> sum * 256 + (b.toInt() and 255) }
        return both.copyOfRange(4, 4 + size) to both.copyOfRange(4 + size, both.size)
    }

    /** Runs work on a thread with the own file and its key, shows what it left, and tells done a text for the screen or null. */
    private fun withOwn(context: Context, done: (String?) -> Unit, work: (ByteArray, ByteArray) -> Unit) {
        val mine = key?.copyOf() ?: return done("The vault is locked.")
        val before = round
        thread(name = "shared") {
            val result = runCatching {
                synchronized(files) {
                    work(sealedOrRaise(context), mine)
                    ++reads to readWithKey(sealedOrRaise(context), mine)
                }
            }
            main.post {
                if (before == round) result.onSuccess { (read, opened) -> take(read, opened) }
                if (result.isSuccess) Talks.tellAll("changed")
                mine.fill(0)
                done(result.exceptionOrNull()?.let { it.message ?: "That could not be saved." })
            }
        }
    }

    private val NOTHING = ByteArray(0)

    /** A new group with nothing in it. On the main thread, as the ones below. */
    fun newGroup(context: Context, name: String, done: (String?) -> Unit) = withOwn(context, done) { own, key ->
        val (fresh, file) = twoFiles(synchronized(this) { shared(1, own, key, name.trim().toByteArray(), NOTHING, NOTHING) })
        val before = readWithKeyOnly(own, key).groups.map { it.id }
        val group = readWithKeyOnly(fresh, key).groups.first { it.id !in before }
        // its file first: a key without a file can be made good, a file without its key not
        writeGroup(group, file)
        writeChecked(context, fresh, key.copyOf())
    }

    private fun readWithKeyOnly(data: ByteArray, key: ByteArray) = synchronized(this) { read(open(data, key)) }

    /** Moves an entry of the own vault into a group, where the people of that group get it. */
    fun share(context: Context, entry: Entry, group: Group, done: (String?) -> Unit) = withOwn(context, done) { own, key ->
        val there = groupData(group) ?: throw VaultException(notHere(group))
        val (fresh, file) = twoFiles(synchronized(this) { shared(4, own, key, entry.id.toByteArray(), there, hexBytes(group.key)) })
        // where it goes first: for a moment it is in both, never in neither
        writeGroup(group, file)
        writeChecked(context, fresh, key.copyOf())
    }

    /** Takes an entry out of its group and back into the own vault. The others lose it with their next sync. */
    fun unshare(context: Context, entry: Entry, done: (String?) -> Unit) = withOwn(context, done) { own, key ->
        val group = groups.find { it.id == entry.shared } ?: throw VaultException("The entry is not shared.")
        val (file, fresh) = twoFiles(synchronized(this) { shared(4, groupFile(group.id).readBytes(), hexBytes(group.key), entry.id.toByteArray(), own, key) })
        writeChecked(context, fresh, key.copyOf())
        writeGroup(group, file)
    }

    /** Lets go of a group. Its entries are no longer on this phone; move those to keep out first. */
    fun dropGroup(context: Context, group: Group, done: (String?) -> Unit) = withOwn(context, done) { own, key ->
        writeChecked(context, synchronized(this) { shared(3, own, key, group.id.toByteArray(), NOTHING, NOTHING) }, key.copyOf())
        groupFile(group.id).delete()
    }

    /** Whether a shared group has its file here. */
    fun hasShared(context: Context) = File(context.filesDir, "shared").listFiles()?.any { it.name.endsWith(".agneta") } == true

    /** Why nothing can be put in a group whose file is not on this phone: the own vault carries its key to every device, not its entries. */
    fun notHere(group: Group) = if (group.mine) "The entries of \"${group.name}\" are on another phone of yours. Share the entry from that phone."
        else "\"${group.name}\" has not come to this phone yet. Sync with the person who shares it first."

    /** The file of a group as it is here, or null. On a thread of its own, as the two below. */
    fun groupData(group: Group): ByteArray? = synchronized(files) { runCatching { groupFile(group.id).readBytes() }.getOrNull() }

    /** id to when it was last changed, of everything in a group's file, the trash too. */
    fun groupState(group: Group, data: ByteArray): Map<String, String> =
        synchronized(this) { read(open(data, hexBytes(group.key)), group.id) }.entries.associate { it.id to it.modified + it.deleted }

    /**
     * Brings in what another person has in their copy of a group, and returns
     * the file as it is here afterwards. Their file has to open with the
     * group's key and be that group's; anything else is refused.
     */
    fun takeGroup(group: Group, theirs: ByteArray): ByteArray {
        synchronized(files) {
            val old = runCatching { groupFile(group.id).readBytes() }.getOrNull()
            val data = if (old == null) theirs else {
                val (how, merged) = mergedWith(old, hexBytes(group.key), theirs, emptyList())
                if (how == Merge.Ours) return old
                merged
            }
            writeGroup(group, data)
            reread()
            return data
        }
    }

    /** Keeps the key of a group another person shares. False when this vault let go of that group before. */
    fun acceptGroup(context: Context, id: String, name: String, groupKey: String): Boolean {
        val mine = key?.copyOf() ?: return false
        try {
            synchronized(files) {
                val text = JSONObject().put("id", id).put("name", name.take(60)).put("key", groupKey).toString().toByteArray()
                val fresh = try {
                    synchronized(this) { shared(2, sealedOrRaise(context), mine, text, NOTHING, NOTHING) }
                } catch (_: VaultException) {
                    return false
                } finally {
                    text.fill(0)
                }
                writeChecked(context, fresh, mine.copyOf()).key.fill(0)
                reread()
                return true
            }
        } finally {
            mine.fill(0)
        }
    }

    /** Shows what the files have now, if the vault is open. */
    private fun reread() = main.post { Talks.app?.let { context -> refresh(context) { Talks.vaultArrived?.invoke() } } }

    @Synchronized
    private fun sealChanged(old: ByteArray, key: ByteArray, change: JSONObject): ByteArray {
        val text = change.toString().toByteArray()
        try {
            return changed(old, key, text)
        } finally {
            text.fill(0)
        }
    }

    @Synchronized
    private fun readWithKey(data: ByteArray, key: ByteArray): Opened {
        val own = read(open(data, key))
        val mark = Crypto.sha256(data).take(2).joinToString("") { "%02X".format(it) }
        // the entries of the shared groups stand among the own ones; a group whose file is not here yet has none
        // An ID stands for one entry here, and the own vault comes first: a
        // group that brings an ID the own vault has does not get the changes
        // meant for the own entry.
        val all = (own.entries + own.groups.flatMap { group ->
            runCatching { read(open(groupFile(group.id).readBytes(), hexBytes(group.key)), group.id).entries }.getOrDefault(emptyList())
        }).distinctBy { it.id }.inOrder()
        val (trash, entries) = all.partition { it.deleted != "" }
        return Opened(entries, trash.sortedByDescending { it.deleted }, key, "Revision ${own.number} · $mark", own.made, own.groups)
    }

    fun newId() = Crypto.random(16).joinToString("") { "%02x".format(it) }

    @Synchronized
    fun makePassword(recipe: Recipe) = String(newPassword(recipe.length, recipe.boxes, recipe.symbols.toByteArray()))

    /** The setups for one-time codes in the QR codes of a gray picture. Raises for another kind of code. */
    @Synchronized
    fun scan(gray: ByteArray, width: Int, height: Int): List<String> = String(scanCodes(gray, width, height)).split('\n').filter { it != "" }

    /** The passwords that deserve a change, as IDs with what is the matter. done gets null and a text for the screen when it did not work. */
    fun audit(context: Context, days: Int, done: (List<Pair<String, String>>?, String) -> Unit) {
        val mine = key?.copyOf() ?: return done(null, "The vault is locked.")
        val before = round
        thread(name = "audit") {
            val result = runCatching {
                val data = sealedOrRaise(context)
                String(synchronized(this) { audit(data, mine, days) }).lines().filter { it != "" }.map { it.substringBefore(' ') to it.substringAfter(' ') }
            }
            mine.fill(0)
            main.post { if (before == round) done(result.getOrNull(), result.exceptionOrNull()?.message ?: "") }
        }
    }

    class Export(val logins: Int, val notes: Int, val hasCoded: Boolean)

    /** On a thread of its own. Raises when it is no export. */
    fun lookAtExport(bytes: ByteArray): Export = String(synchronized(this) { exportFacts(bytes) }).split('\n').let { Export(it[0].toInt(), it[1].toInt(), it[2] == "1") }

    /** Adds all of it and saves the file. done gets how many are new and how many notes are cards or addresses, the rows that deserve a look, and a text when nothing was added. */
    fun addExport(context: Context, export: ByteArray, decode: Boolean, done: (List<Int>, List<String>, String?) -> Unit) =
        rework(context, { file, key -> withExport(file, key, export, decode) }, done)

    /** Makes cards and people of LastPass's notes, which go to the trash. done gets how many, and a text when it did not work. */

    /** For what changes many entries at once. The answer of act is a line with numbers, other lines, an empty one, and the new file. */
    private fun rework(context: Context, act: (ByteArray, ByteArray) -> ByteArray, done: (List<Int>, List<String>, String?) -> Unit) {
        val mine = key?.copyOf() ?: return done(emptyList(), emptyList(), "The vault is locked.")
        val before = round
        thread(name = "import") {
            val result = runCatching {
                val (lines, read) = synchronized(files) {
                    val answer = synchronized(this) { act(sealedOrRaise(context), mine) }
                    // the text ends with an empty line, and the file begins with its name
                    val end = (1 until answer.size).first { answer[it - 1] == '\n'.code.toByte() && answer[it] == '\n'.code.toByte() }
                    val data = answer.copyOfRange(end + 1, answer.size)
                    val opened = writeChecked(context, data, mine)
                    String(answer, 0, end).lines().filter { it != "" } to (++reads to opened)
                }
                main.post { if (before == round) take(read.first, read.second) }
                lines
            }
            main.post {
                if (result.isSuccess) Talks.tellAll("changed")
                mine.fill(0)
                result.onSuccess { done(it[0].split(' ').map(String::toInt), it.drop(1), null) }.onFailure { done(emptyList(), emptyList(), it.message ?: "It did not work.") }
            }
        }
    }

    /** Reads what came from the computer, if the vault is open. done is told when entries is new. */
    fun refresh(context: Context, done: () -> Unit) {
        val mine = key?.copyOf() ?: return
        val before = round
        thread(name = "refresh") {
            val result = runCatching {
                val (file, read) = synchronized(files) { sealedOrRaise(context) to ++reads }
                read to readWithKey(file, mine)
            }
            main.post {
                result.onSuccess { (read, opened) ->
                    if (before == round) {
                        take(read, opened)
                        done()
                    }
                }
                // a new file the old key does not open, after a new master
                // password: locked, the screen asks to open the new one
                result.onFailure { if (before == round) lock() }
                mine.fill(0)
            }
        }
    }

    /** The code that is valid now, the seconds it has left, and how long each one lasts. */
    @Synchronized
    fun codeNow(secret: String): Triple<String, Int, Int>? =
        String(code(secret.toByteArray(), System.currentTimeMillis() / 1000)).split(' ').takeIf { it.size == 3 }?.let { Triple(it[0], it[1].toInt(), it[2].toInt()) }

    private class Read(val entries: List<Entry>, val number: Int, val made: List<Made>, val groups: List<Group>, val id: String, val isShared: Boolean)

    /** What is in a file. shared is the ID of the group whose file it is. */
    private fun read(json: ByteArray, shared: String = ""): Read {
        val all = try {
            JSONObject(String(json))
        } finally {
            json.fill(0)
        }
        if (all.optInt("format") > VAULT_FORMAT) throw VaultException(NEWER)
        val list = all.getJSONArray("entries")
        val icons = all.optJSONArray("icons")?.let { a -> (0 until a.length()).associate { a.optString(it).let { line -> line.substringBefore('=') to line.substringAfter('=') } } }
            ?: emptyMap()
        val entries = (0 until list.length()).map(list::getJSONObject).map { o ->
            Entry(
                o.getString("id"), kindOf(o.optString("kind")), o.optBoolean("favorite"), o.optString("name"), o.optString("url"),
                o.optString("username"), o.optString("password"), o.optString("totp"), o.optString("notes"), o.optString("group"),
                o.objects("extra").map { it.optString("name") to it.optString("value") },
                o.objects("attachments").map { Attached(it.optString("id"), it.optString("name"), it.optLong("size"), it.optString("key"), it.optString("sha256")) },
                o.optJSONArray("programs")?.let { a -> (0 until a.length()).map(a::optString) } ?: emptyList(),
                o.objects("history").map { Earlier(it.optString("when"), it.optString("field"), it.optString("value")) }.filter { it.value != "" },
                o.optString("created"), o.optString("modified"), o.optString("passwordset"),
                icons[hostOf(o.optString("url"))] ?: "", o.optString("deleted"),
                (CARD_FIELDS + PERSON_FIELDS).associateWith { o.optString(it) }.filterValues { it != "" },
                o.optString("passkey"), shared
            )
        }
        // a shared group keeps no keys of other groups, whatever its file says
        val groups = if (shared != "") emptyList() else all.objects("shared").map { Group(it.optString("id"), it.optString("name"), it.optString("key"), it.optBoolean("mine")) }
            .filter { GROUP_ID.matches(it.id) }
        return Read(entries, all.optInt("revision"), all.objects("made").map { Made(it.optString("password"), it.optString("site"), it.optString("when")) }, groups,
            all.optString("vaultid"), all.optBoolean("sharedvault"))
    }

    /** Entries from before there were kinds are logins. One that is not known would lose what it has with the next change. */
    private fun kindOf(key: String) = if (key == "") Kind.Login else Kind.entries.find { it.key == key } ?: throw VaultException(NEWER)

    // VaultFormat in vaultstore.pas, and its words
    private const val VAULT_FORMAT = 4
    // as DeadBlobDays and MaxAttachmentSize in vaultstore.pas
    private const val DEAD_FILE_DAYS = 60
    private const val MOST_FILE_BYTES = 100 * 1024 * 1024
    private const val NEWER = "This vault was saved by a newer Agneta. Update Agneta here first."

    /** As the computer has it: lower case, no www. and no port. */
    private fun hostOf(url: String) = url.trim().substringAfter("://").takeWhile { it !in "/?#" }.substringAfterLast('@')
        .substringBefore(':').lowercase().removePrefix("www.").trimEnd('.')

    private fun JSONObject.objects(name: String) = optJSONArray(name)?.let { a -> (0 until a.length()).map(a::getJSONObject) } ?: emptyList()

    /** Favorites first, then as a phone book of this language has it. */
    private fun List<Entry>.inOrder(): List<Entry> {
        val collator = Collator.getInstance()
        return map { it to collator.getCollationKey(it.title) }
            .sortedWith(compareByDescending<Pair<Entry, CollationKey>> { it.first.favorite }.thenBy { it.first.letter != "#" }
                // a letter with an accent stands under the plain one, whatever the language does
                .thenBy { collator.getCollationKey(it.first.letter) }.thenBy { it.second })
            .map { it.first }
    }

    fun opened(it: Opened) {
        entries = it.entries
        trash = it.trash
        revision = it.revision
        made = it.made
        groups = it.groups
        key = it.key
        leftAt = 0
        onOpen.toList().forEach { it() }
        // what other phones changed can come in now
        Talks.syncPhones()
    }

    fun lock() {
        main.removeCallbacks(lockLater)
        entries = null
        trash = emptyList()
        made = emptyList()
        groups = emptyList()
        key?.fill(0)
        key = null
        round++
        onLock.toList().forEach { it() }
    }

    /** A screen of the app went out of sight. The next one is there before that. */
    fun left() {
        if (Talks.onScreen > 0) return
        leftAt = SystemClock.elapsedRealtime()
        main.removeCallbacks(lockLater)
        main.postDelayed(lockLater, lockAfter)
    }

    /** The timer stands still while the phone sleeps, this clock does not. */
    fun lockWhenOld() {
        if (leftAt > 0 && SystemClock.elapsedRealtime() - leftAt >= lockAfter) lock()
    }

    fun cameBack() {
        main.removeCallbacks(lockLater)
        lockWhenOld()
        leftAt = 0
    }

    private var isWatching = false

    /** Locks when the screen goes off, also once all screens of the app are closed. */
    fun watchScreen(context: Context) {
        if (isWatching) return
        isWatching = true
        context.applicationContext.registerReceiver(object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = lock()
        }, IntentFilter(Intent.ACTION_SCREEN_OFF))
    }
}
