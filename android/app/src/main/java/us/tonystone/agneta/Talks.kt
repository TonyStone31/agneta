package us.tonystone.agneta

import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.concurrent.CompletableFuture
import java.util.concurrent.ConcurrentHashMap

/** One question from the computer; the answer is the secret, or null for no. */
class Ask(val number: String, val computer: Store.Computer) {
    val answer = CompletableFuture<ByteArray?>()
}

/** What the service and the screens share. Set and read on the main thread. */
object Talks {
    val main = Handler(Looper.getMainLooper())

    /** The open pairing screen, if any. A pairing is refused without it. */
    @Volatile var pairingScreen: ((Pairing) -> PairingAnswer)? = null
    /** Told when too many pairings were begun and broken off. */
    @Volatile var pairingDisturbed: (() -> Unit)? = null

    /** How many of the app's own screens are in sight. */
    @Volatile var onScreen = 0
    /** Told when the computer sent newer passwords. */
    @Volatile var vaultArrived: (() -> Unit)? = null

    /** Computers keep a line open; these tell them something. */
    val lines = ConcurrentHashMap<String, (String) -> Unit>()

    /** Any context of the app, for what begins without a screen. */
    @Volatile var app: Context? = null

    /** But not the one with this mark. The phones that were connected from here hear of a change by a call. */
    fun tellAll(news: String, except: String? = null) {
        lines.forEach { (mark, tell) -> if (mark != except) tell(news) }
        if (news == "changed") syncPhones()
    }

    fun syncPhones() {
        val context = app ?: return
        main.post { PhoneSync.kick(context) }
    }

    /** The computers that keep a line open now, by mark, with their names. */
    val connected = ConcurrentHashMap<String, String>()
    /** What goes over the air right now, for the status line, or "". */
    @Volatile var doing = ""
    /** The mark of the computer or phone that doing is about, or "". */
    @Volatile var doingWith = ""
    /** Told when connected or doing changed. */
    @Volatile var statusChanged: (() -> Unit)? = null
    fun changed() = main.post { statusChanged?.invoke() }

    @Volatile var ask: Ask? = null
    /** Told when the computer gave up, so the prompt can go away. */
    @Volatile var askGone: (() -> Unit)? = null
}

/** The steps of a pairing that need the person; they come from any thread. */
interface PairingAnswer {
    /** Waits for the person to compare the numbers. */
    fun numbersMatch(): Boolean
    /** Waits for the finger and keeps the secret. */
    fun store(id: ByteArray, secret: ByteArray): Boolean
    fun finished(problem: String?)
}
