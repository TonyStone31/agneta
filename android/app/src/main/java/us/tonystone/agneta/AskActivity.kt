package us.tonystone.agneta

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.os.CancellationSignal
import android.security.keystore.KeyPermanentlyInvalidatedException

/** Asks for the finger. It opens over the lock screen too. */
class AskActivity : Activity() {
    private val stop = CancellationSignal()
    private var ask: Ask? = null

    /** The page that says why this phone cannot unlock the computer is up. It stays until the person leaves it. */
    private var explaining = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val store = Store(this)
        val screen = Screen(this)
        // the computer has its no already; this only says why
        intent.getStringExtra(LOST)?.let { mark ->
            val computer = store.computers.find { it.mark == mark } ?: return finish()
            setContentView(screen.view)
            return explain(screen, computer)
        }
        val ask = Talks.ask
        if (ask == null) {
            finish()
            return
        }
        this.ask = ask
        val computer = ask.computer
        // forgotten since the question came in
        if (store.find(computer.id) == null) {
            ask.answer.complete(null)
            finish()
            return
        }
        screen.title("Unlock Agneta on ${computer.name}?")
        screen.number(ask.number)
        screen.text("Only go on if you asked for it just now and the computer shows the same number.")
        setContentView(screen.view)
        Talks.askGone = { finish() }
        val cipher = try {
            computer.cipherToRead()
        } catch (_: KeyPermanentlyInvalidatedException) {
            ask.answer.complete(null)
            store.loseKeys()
            Talks.askGone = null
            explain(screen, computer)
            return
        }
        askFinger(this, "Unlock Agneta on ${computer.name}?", "Number ${ask.number}", "The computer has to show the same number.", cipher, stop) { unlocked, _ ->
            ask.answer.complete(unlocked?.let(computer::secret))
            finish()
        }
    }

    private fun explain(screen: Screen, computer: Store.Computer) {
        explaining = true
        screen.clear()
        screen.title("This phone cannot unlock ${computer.name} right now")
        screen.text("The fingerprints or faces on this phone changed, so Android erased the key that Agneta kept. Unlock ${computer.name} with the master password. Then choose Phone in its menu and connect this phone once more, and the phone unlocks it again.")
        screen.text("Your passwords still go back and forth between the two.")
        screen.button("Close") { finish() }
    }

    /** A request that comes while the explanation is up takes its place. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (!explaining) return
        setIntent(intent)
        recreate()
    }

    override fun onDestroy() {
        Talks.askGone = null
        stop.cancel()
        if (!isChangingConfigurations) ask?.answer?.complete(null)
        super.onDestroy()
    }

    companion object {
        /** In the intent: the mark of a computer this phone has no key for anymore. */
        const val LOST = "lost"
    }
}
