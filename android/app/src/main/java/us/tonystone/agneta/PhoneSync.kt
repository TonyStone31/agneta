package us.tonystone.agneta

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Intent
import android.content.IntentFilter
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import android.content.Context
import android.content.pm.PackageManager
import android.os.SystemClock
import android.util.Log
import java.io.Closeable
import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.concurrent.thread

/**
 * Keeps this phone and the other phones of the same person up to date, the
 * way a computer does it for its phones: it asks what the other has, fetches that when it was changed
 * there, merges, and sends the result. Each talk is a call of its own.
 */
object PhoneSync {
    private const val TAG = "Agneta"
    /** A phone that did not answer is left alone this long, unless the person asks. */
    private const val AWAY_MS = 120_000L
    private val busy = AtomicBoolean()
    /** Asked for while a round was going on. */
    private val again = AtomicBoolean()
    private val awaySince = ConcurrentHashMap<String, Long>()

    /** What the last try came to, by the mark of the phone: "" for good, else words for the screen. */
    val notes = ConcurrentHashMap<String, String>()
    /** When each one last had the same file as this phone. */
    val syncedAt = ConcurrentHashMap<String, Long>()

    /** An open line to a phone: Bluetooth, or TCP in a test build, which an emulator needs. */
    @SuppressLint("MissingPermission")
    fun connect(context: Context, address: String): Pair<Closeable, Wire> {
        if (BuildConfig.DEBUG && address.startsWith("tcp:")) {
            val socket = Socket()
            socket.connect(InetSocketAddress(address.substring(4).substringBeforeLast(':'), address.substringAfterLast(':').toInt()), 5000)
            return socket to Wire(socket.getInputStream(), socket.getOutputStream())
        }
        if (context.checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED) throw IOException("no permission")
        val adapter = context.getSystemService(BluetoothManager::class.java)?.adapter?.takeIf { it.isEnabled } ?: throw IOException("Bluetooth is off")
        val socket = adapter.getRemoteDevice(address).createInsecureRfcommSocketToServiceRecord(ListenService.PHONE_SERVICE)
        try {
            // a search that is going on would be in the way
            runCatching { adapter.cancelDiscovery() }
            socket.connect()
        } catch (e: Exception) {
            runCatching { socket.close() }
            throw e
        }
        return socket to Wire(socket.inputStream, socket.outputStream)
    }

    /** The addresses of the phones that can be seen now. One search takes about twelve seconds. */
    @SuppressLint("MissingPermission")
    fun near(context: Context, adapter: BluetoothAdapter): List<String> {
        val found = LinkedHashSet<String>()
        val over = CountDownLatch(1)
        val hears = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action == BluetoothAdapter.ACTION_DISCOVERY_FINISHED) return over.countDown()
                // the call with the class is from Android 13
                @Suppress("DEPRECATION")
                val device = intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE) ?: return
                if (device.bluetoothClass?.majorDeviceClass == BluetoothClass.Device.Major.PHONE) synchronized(found) { found += device.address }
            }
        }
        context.registerReceiver(hears, IntentFilter(BluetoothDevice.ACTION_FOUND).apply { addAction(BluetoothAdapter.ACTION_DISCOVERY_FINISHED) })
        try {
            runCatching { adapter.cancelDiscovery() }
            if (adapter.startDiscovery()) over.await(20, TimeUnit.SECONDS)
        } finally {
            runCatching { adapter.cancelDiscovery() }
            runCatching { context.unregisterReceiver(hears) }
        }
        return synchronized(found) { found.toList() }
    }

    private fun <T> call(context: Context, phone: Store.Computer, talk: (Wire) -> T): T {
        val (line, wire) = connect(context, phone.address)
        return line.use { talk(wire) }
    }

    /**
     * Syncs with every phone that was connected from here. On the main
     * thread; it returns at once. asked is true when the person wants it now.
     */
    fun kick(context: Context, asked: Boolean = false) {
        val app = context.applicationContext
        val phones = Store(app).callable
        if (phones.isEmpty() || !Vault.isWanted(app) || !Vault.exists(app)) return
        if (!busy.compareAndSet(false, true)) {
            // what changed meanwhile goes with one more round
            again.set(true)
            return
        }
        again.set(false)
        val key = Vault.keyNow()
        thread(name = "phone-sync") {
            try {
                val now = SystemClock.elapsedRealtime()
                for (phone in phones) {
                    if (!asked && now - (awaySince[phone.mark] ?: -AWAY_MS) < AWAY_MS) continue
                    val note = try {
                        round(app, phone, key?.copyOf()).also { awaySince.remove(phone.mark) }
                    } catch (_: UnknownHere) {
                        "${phone.name} no longer knows this phone. Forget it here and connect it again."
                    } catch (e: WrongKeyException) {
                        "${phone.name} has a different master password, so the two phones cannot sync. A computer with Agneta that both are connected to brings them together."
                    } catch (e: VaultException) {
                        e.message ?: "The vault of ${phone.name} could not be read."
                    } catch (e: IOException) {
                        Log.i(TAG, "phone sync: ${e.message}")
                        awaySince[phone.mark] = now
                        if (e is ProtocolError) "${phone.name} sent something unexpected. Update Agneta on both phones." else "${phone.name} is not in reach."
                    } catch (e: Exception) {
                        // an answer that does not open with the keys of the talk, as from another device at that address
                        Log.i(TAG, "phone sync: ${e.javaClass.simpleName}")
                        awaySince[phone.mark] = now
                        "${phone.name} sent something unexpected. Update Agneta on both phones."
                    }
                    notes[phone.mark] = note
                    Talks.changed()
                }
            } finally {
                key?.fill(0)
                busy.set(false)
                Talks.doing = ""
                Talks.doingWith = ""
                Talks.changed()
                if (again.getAndSet(false)) Talks.main.post { kick(app, asked) }
            }
        }
    }

    private fun round(context: Context, phone: Store.Computer, key: ByteArray?): String {
        try {
            val called = Called(phone.id, phone.channelKey)
            val (now, last) = Vault.sealedAndLast(context, phone)
            var file = now ?: return ""
            Talks.doing = "Syncing with ${phone.name}"
            Talks.doingWith = phone.mark
            Talks.changed()
            var answer = call(context, phone) { Calling.vault(it, called, file, last) }
            if (answer.outcome == Calling.Outcome.Changes) {
                val theirs = answer.theirs!!
                if (key == null) return "${phone.name} has changes. They come in when you unlock Agneta here."
                file = Vault.takeChanges(context, key.copyOf(), theirs, Store(context).phones.map { it.id })
                // it has this one now, and the next file follows it
                Vault.markCame(context, phone, theirs)
                answer = call(context, phone) { Calling.vault(it, called, file, Crypto.sha256(theirs)) }
            }
            when (answer.outcome) {
                Calling.Outcome.NotWanted -> return "${phone.name} is set to unlock only. Turn on \"Keep my passwords on this phone\" there."
                // changed there again meanwhile: one more round takes it
                Calling.Outcome.Changes -> { again.set(true); return "" }
                else -> Vault.markCame(context, phone, file)
            }
            syncedAt[phone.mark] = System.currentTimeMillis()
            // the files of attachments need the key, which says what a good one is
            if (key != null) files(context, phone, called, file, key)
            return ""
        } finally {
            key?.fill(0)
        }
    }

    private fun files(context: Context, phone: Store.Computer, called: Called, file: ByteArray, key: ByteArray) {
        val attached = Vault.attachedIn(file, key).associateBy { it.id }
        if (attached.isEmpty()) return
        fun hex(id: ByteArray) = id.joinToString("") { "%02x".format(it) }
        val named = attached.keys.map { id -> ByteArray(16) { id.substring(it * 2, it * 2 + 2).toInt(16).toByte() } }
        call(context, phone) { wire ->
            Calling.files(wire, called, named, { Vault.hasFile(context, attached.getValue(hex(it))) }, { Vault.fileData(context, it) },
                { id, data -> Vault.keepChecked(context, attached.getValue(hex(id)), data) })
        }
        Vault.dropOldFiles(context, named)
    }
}
