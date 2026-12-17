package us.tonystone.agneta

import android.app.Activity
import android.os.Bundle
import android.os.CancellationSignal
import android.security.keystore.KeyPermanentlyInvalidatedException

/** Asks for the finger. It opens over the lock screen too. */
class AskActivity : Activity() {
    private val stop = CancellationSignal()
    private var ask: Ask? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val ask = Talks.ask
        if (ask == null) {
            finish()
            return
        }
        this.ask = ask
        val store = Store(this)
        val computer = ask.computer
        // forgotten since the question came in
        if (store.find(computer.id) == null) {
            ask.answer.complete(null)
            finish()
            return
        }
        val screen = Screen(this)
        screen.title("Unlock Agneta on ${computer.name}?")
        screen.number(ask.number)
        screen.text("Only go on if you asked for it just now and the computer shows the same number.")
        setContentView(screen.view)
        Talks.askGone = { finish() }
        val cipher = try {
            computer.cipherToRead()
        } catch (_: KeyPermanentlyInvalidatedException) {
            ask.answer.complete(null)
            store.forget(computer)
            screen.clear()
            screen.title("Pair again")
            screen.text("The fingerprints or faces on this phone changed, so Android threw the key away. Unlock the computer with the master password and set up the phone again.")
            Talks.askGone = null
            return
        }
        askFinger(this, "Unlock Agneta on ${computer.name}?", "Number ${ask.number}", "The computer has to show the same number.", cipher, stop) { unlocked, _ ->
            ask.answer.complete(unlocked?.let(computer::secret))
            finish()
        }
    }

    override fun onDestroy() {
        Talks.askGone = null
        stop.cancel()
        if (!isChangingConfigurations) ask?.answer?.complete(null)
        super.onDestroy()
    }
}
