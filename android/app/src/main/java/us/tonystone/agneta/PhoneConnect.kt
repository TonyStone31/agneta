package us.tonystone.agneta

import android.annotation.SuppressLint
import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.SystemClock
import java.io.Closeable
import java.io.IOException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * Connects another phone from the one that has the vault: it calls, both show
 * the same number, and the other phone gets a way into this vault that it
 * keeps behind its fingerprint or face. done gets words for the settings.
 */
class PhoneConnect(private val activity: Activity, private val screen: Screen, private val store: Store, private val done: (String) -> Unit) {
    @Volatile private var stopped = false
    @Volatile private var line: Closeable? = null
    private var key: ByteArray? = null

    /** From the screen, when the person leaves it. */
    fun stop() {
        stopped = true
        runCatching { line?.close() }
        key?.fill(0)
        Vault.onLock -= whenLocked
        Talks.main.removeCallbacks(tooLate)
    }

    /** The key does not outlive the open vault. */
    private val whenLocked: () -> Unit = { end("The vault was locked, so nothing was connected.") }
    private val tooLate = Runnable { end("The other phone did not answer in time. Try again.") }

    private fun end(words: String) = activity.runOnUiThread {
        val wasStopped = stopped
        stop()
        if (!wasStopped && !activity.isDestroyed) done(words)
    }

    @SuppressLint("MissingPermission")  // the caller has asked
    fun start() {
        key = Vault.keyNow() ?: return end("Unlock Agneta first: tap \"Show my passwords\", then come back here.")
        Vault.onLock += whenLocked
        Talks.main.postDelayed(tooLate, WAIT_MS + 60_000)
        val adapter = activity.getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter?.isEnabled != true && !BuildConfig.DEBUG) return end("Bluetooth is off. Turn it on first.")
        screen.clear()
        screen.title("Looking for the other phone")
        screen.text("Open Agneta on the other phone now. On a new one choose \"Get my vault from another phone...\". If it is set up already, open its settings and choose \"Wait for my other phone\".")
        screen.text("It asks to be visible for two minutes; allow that. The phones are not paired in Android's settings, so neither gets anything of the other but Agneta's vault. Keep them close to each other.")
        screen.button("Cancel") { end("") }
        thread(name = "phone-pairing") {
            val until = SystemClock.elapsedRealtime() + WAIT_MS
            while (!stopped && SystemClock.elapsedRealtime() < until) {
                // an emulator has no Bluetooth; the test build reaches another one over TCP
                val near = (if (BuildConfig.DEBUG) listOf("tcp:10.0.2.2:47321") else emptyList()) + (if (adapter?.isEnabled == true) PhoneSync.near(activity, adapter) else emptyList())
                for (address in near) {
                    if (stopped) return@thread
                    try {
                        val (open, wire) = PhoneSync.connect(activity, address)
                        line = open
                        val made = CallPairing(wire, store.ownName)
                        activity.runOnUiThread { if (!stopped) compare(made, address) }
                        return@thread
                    } catch (_: IOException) {
                        // no Agneta there, or it is not waiting
                        runCatching { line?.close() }
                    }
                }
                Thread.sleep(2000)
            }
            end("No phone was found that waits for this one. Agneta has to be open there, on the screen that waits, and the phone visible.")
        }
    }

    private fun compare(pairing: CallPairing, address: String) {
        screen.clear()
        screen.title("Does ${pairing.phone} show this number?")
        screen.number(pairing.number.chunked(3).joinToString(" "))
        screen.text("It gets everything in your vault, the trash too, and can change it. Connect only a phone of your own.")
        screen.button("Yes, it is the same") { give(pairing, address) }
        screen.button("No, it differs") { end("The numbers were different, so nothing was connected. Try again.") }
        screen.button("Cancel") { end("") }
    }

    private fun give(pairing: CallPairing, address: String) {
        // the number stays: the other phone still asks about it
        screen.answered("Now confirm it on ${pairing.phone}. It asks for the number, and then for your fingerprint or face.") { end("") }
        val mine = key?.copyOf() ?: return end("")
        thread(name = "phone-pairing") {
            val secret = Crypto.random(Crypto.SECRET)
            try {
                val id = Crypto.random(Crypto.ID)
                pairing.sendSecret(id, secret)
                // only now, so that a pairing that was given up leaves nothing in the vault
                Vault.addComputer(activity, mine.copyOf(), id, secret)
                for (old in store.savePhone(pairing.phone, id, pairing.channelKey, address)) {
                    Vault.forgetCame(activity, old)
                    PhoneSync.notes.remove(old.mark)
                }
                runCatching { line?.close() }
                // the other phone calls back when something changes there
                activity.runOnUiThread { ListenService.start(activity); PhoneSync.kick(activity, true) }
                end("${pairing.phone} is connected. Your passwords go over now; it opens them with your fingerprint or face there.")
            } catch (e: Exception) {
                end(if (e is IOException) "${pairing.phone} did not finish it, so nothing was connected. Try again." else "The other phone was not connected: ${e.message}")
            } finally {
                secret.fill(0)
                mine.fill(0)
            }
        }
    }

    private companion object {
        const val WAIT_MS = 180_000L
    }
}
