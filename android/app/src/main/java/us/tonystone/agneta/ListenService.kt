package us.tonystone.agneta

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothServerSocket
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.hardware.Sensor
import android.hardware.SensorManager
import android.hardware.TriggerEvent
import android.hardware.TriggerEventListener
import android.os.Build
import android.os.IBinder
import android.os.SystemClock
import android.util.Log
import java.io.Closeable
import java.io.InputStream
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.util.UUID
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import java.util.concurrent.locks.ReentrantLock
import java.util.concurrent.atomic.AtomicInteger
import kotlin.concurrent.thread

/** Waits for the computer. It is asleep until a connection comes in. */
class ListenService : Service() {
    private val servers = mutableListOf<BluetoothServerSocket>()
    private var testServer: ServerSocket? = null
    private val store by lazy { Store(this) }
    /** One at a time; another computer waits a little for its turn. */
    private val delivering = ReentrantLock()
    private val brokenOff = AtomicInteger()
    private val notifications by lazy { getSystemService(NotificationManager::class.java) }

    private val bluetoothChanged = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.getIntExtra(BluetoothAdapter.EXTRA_STATE, 0) == BluetoothAdapter.STATE_ON) listen()
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        Talks.app = applicationContext
        notifications.createNotificationChannel(NotificationChannel(QUIET, "Waiting for the computer", NotificationManager.IMPORTANCE_MIN))
        notifications.createNotificationChannel(NotificationChannel(LOUD, "Unlock requests", NotificationManager.IMPORTANCE_HIGH))
        notifications.createNotificationChannel(NotificationChannel(UPDATES, "New versions", NotificationManager.IMPORTANCE_HIGH))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        startForeground(
            1, Notification.Builder(this, QUIET).setSmallIcon(R.drawable.ic_key).setContentTitle(if (store.callable.isNotEmpty() && store.computers.none { !it.isPhone }) "Ready to sync with your other phone" else if (store.computers.size > 1) "Ready to unlock your computers" else "Ready to unlock the computer")
                .setContentIntent(open).setOngoing(true).build(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
        )
        registerReceiver(bluetoothChanged, IntentFilter(BluetoothAdapter.ACTION_STATE_CHANGED))
        listen()
        if (BuildConfig.DEBUG) listenForTests()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int) = START_STICKY

    override fun onDestroy() {
        unregisterReceiver(bluetoothChanged)
        stopListening()
        runCatching { testServer?.close() }
        super.onDestroy()
    }

    @SuppressLint("MissingPermission")  // start() has checked
    private fun listen() {
        stopListening()
        listOf(SERVICE, HOLD_SERVICE).forEach { listenFor(it, false) }
        // Phones are not paired in Android's settings, which would open more
        // than Agneta to each other. Nothing here trusts the line anyway.
        listenFor(PHONE_SERVICE, true)
    }

    private fun stopListening() {
        servers.forEach { runCatching { it.close() } }
        servers.clear()
    }

    @SuppressLint("MissingPermission")
    private fun listenFor(service: UUID, unpaired: Boolean) {
        val mine = runCatching {
            getSystemService(BluetoothManager::class.java)?.adapter?.run {
                if (unpaired) listenUsingInsecureRfcommWithServiceRecord("Agneta", service) else listenUsingRfcommWithServiceRecord("Agneta", service)
            }
        }.onFailure { Log.w(TAG, "Bluetooth is not listening", it) }.getOrNull() ?: return
        servers.add(mine)
        thread(name = "bluetooth") {
            while (true) {
                val socket = runCatching { mine.accept() }.getOrNull() ?: break
                talkIn(socket, socket.inputStream, socket.outputStream, runCatching { socket.remoteDevice.address }.getOrDefault(""))
            }
        }
    }

    private fun listenForTests() = thread(name = "test") {
        val mine = runCatching { ServerSocket(47321, 2, InetAddress.getLoopbackAddress()) }.getOrNull() ?: return@thread
        testServer = mine
        while (true) {
            val socket = runCatching { mine.accept() }.getOrNull() ?: break
            // the way back to another emulator, which the test sets up
            talkIn(socket, socket.getInputStream(), socket.getOutputStream(), "tcp:10.0.2.2:47322")
        }
    }

    private fun talkIn(socket: Closeable, input: InputStream, output: OutputStream, from: String) = thread(name = "talk") {
        // a connection that says nothing does not stay
        val late = Runnable { runCatching { socket.close() } }
        Talks.main.postDelayed(late, 5000)
        try {
            socket.use {
                val wire = Wire(input, output)
                val first = wire.receive()
                Talks.main.removeCallbacks(late)
                when (first[0].toInt().toChar()) {
                    'P' -> pair(wire, first, socket, from)
                    // another person: their pairing, and the one talk they have, about shared groups only
                    'Q' -> { Talks.main.removeCallbacks(late); People.pair(this, wire, first, from) }
                    'S' -> People(this).answer(wire, first)
                    'U' -> unlock(wire, first, input)
                    'H' -> hold(wire, first, input)
                    'V' -> takeDelivery(wire, first, Delivery.VERSION) { receiveVault(wire, first, socket, it) }.also { lastWords(wire, socket) }
                    'A' -> takeDelivery(wire, first, Delivery.APP_VERSION) { receiveApp(wire, first, socket, it) }.also { lastWords(wire, socket) }
                    'F' -> takeDelivery(wire, first, Delivery.FILES_VERSION) { swapFiles(wire, first, socket, it) }.also { lastWords(wire, socket) }
                }
            }
        } catch (e: Exception) {
            Log.i(TAG, "connection ended: ${e.message}")
        } finally {
            Talks.main.removeCallbacks(late)
        }
    }

    /** The line stays until the computer has read the last of it, a while at most. */
    private fun lastWords(wire: Wire, socket: Closeable) {
        val limit = Runnable { runCatching { socket.close() } }
        Talks.main.postDelayed(limit, LAST_WORDS_SECONDS * 1000)
        try {
            wire.waitForEnd()
        } finally {
            Talks.main.removeCallbacks(limit)
        }
    }

    private fun pair(wire: Wire, first: ByteArray, socket: Closeable, from: String) {
        val screen = Talks.pairingScreen ?: return
        val limit = Runnable { runCatching { socket.close() } }
        Talks.main.postDelayed(limit, PAIRING_SECONDS * 1000)
        var person: PairingAnswer? = null
        var name = "The other device"
        try {
            // Whoever sits in between could otherwise begin again and again,
            // unseen, until the numbers happen to be the same.
            val pairing = try {
                Pairing(wire, first, store.ownName).also { it.from = from; brokenOff.set(0) }
            } catch (e: Exception) {
                if (brokenOff.incrementAndGet() >= MOST_BROKEN_OFF) {
                    brokenOff.set(0)
                    Talks.pairingScreen = null
                    Talks.main.post { Talks.pairingDisturbed?.invoke() }
                }
                throw e
            }
            name = pairing.computer
            person = screen(pairing)
            // read while the number is shown, to see at once when the computer stops
            val sent = CompletableFuture<Pair<ByteArray, ByteArray>>()
            thread(name = "pairing") {
                try {
                    sent.complete(pairing.receiveSecret())
                } catch (e: Exception) {
                    person.finished("$name stopped, so nothing was connected. Try again.")
                    sent.completeExceptionally(e)
                }
            }
            if (!person.numbersMatch()) {
                person.finished("The numbers were different, so nothing was connected. Try again.")
                return
            }
            val (id, secret) = sent.get()
            if (!person.store(id, secret)) {
                person.finished("Nothing was connected: it needs your fingerprint or face.")
                return
            }
            pairing.confirmStored()
            person.finished(null)
        } catch (e: Exception) {
            Log.i(TAG, "pairing ended: ${e.message}")
            person?.finished("$name stopped, or it took too long, so nothing was connected. Try again.")
        } finally {
            Talks.main.removeCallbacks(limit)
        }
    }

    /** Null when the phone does not know it, and the computer is told so. */
    private fun computerOf(wire: Wire, id: ByteArray) =
        store.find(id).also { if (it == null) wire.send(byteArrayOf('x'.code.toByte())) else store.touch(it) }

    private fun takeDelivery(wire: Wire, first: ByteArray, version: Int, receive: (Store.Computer) -> Unit) {
        val id = UnlockRequest.idOf(first, version)
        // the vault and its files may also come from a phone that this one connected; a new app only from a computer
        val computer = (if (first[0] == 'A'.code.toByte()) null else store.phones.find { it.id.contentEquals(id) }) ?: computerOf(wire, id) ?: return
        if (!delivering.tryLock(TURN_SECONDS, TimeUnit.SECONDS)) return
        Talks.doing = if (first[0] == 'A'.code.toByte()) "Getting the app from ${computer.name}" else "Syncing with ${computer.name}"
        Talks.doingWith = computer.mark
        Talks.changed()
        try {
            receive(computer)
        } finally {
            Talks.doing = ""
            Talks.doingWith = ""
            Talks.changed()
            delivering.unlock()
        }
    }

    /**
     * The line the computer keeps open while its vault is. It notices when the
     * phone leaves. The sensor is the one Android has for somebody who starts
     * to walk; it wakes the phone once and has to be asked again.
     */
    private fun hold(wire: Wire, first: ByteArray, input: InputStream) {
        val computer = computerOf(wire, UnlockRequest.idOf(first, Delivery.HOLD_VERSION)) ?: return
        val line = Delivery(wire, first, computer.channelKey)
        line.answerHold()
        val tell = { news: String -> thread(name = "news") { runCatching { line.tell(news) } }; Unit }
        val sensors = getSystemService(SensorManager::class.java)
        val motion = sensors.getDefaultSensor(Sensor.TYPE_SIGNIFICANT_MOTION)
        val walking = object : TriggerEventListener() {
            override fun onTrigger(event: TriggerEvent) {
                tell("walking")
                if (Talks.lines[computer.mark] === tell) sensors.requestTriggerSensor(this, motion)
            }
        }
        Talks.lines[computer.mark] = tell
        Talks.connected[computer.mark] = computer.name
        Talks.changed()
        if (motion != null) sensors.requestTriggerSensor(walking, motion)
        try {
            // the computer says nothing more; reading ends with the line
            while (input.read() >= 0) Unit
        } finally {
            Talks.lines.remove(computer.mark, tell)
            if (!Talks.lines.containsKey(computer.mark)) Talks.connected.remove(computer.mark)
            Talks.changed()
            if (motion != null) sensors.cancelTriggerSensor(walking, motion)
        }
    }

    private fun receiveVault(wire: Wire, first: ByteArray, socket: Closeable, computer: Store.Computer) {
        val delivery = Delivery(wire, first, computer.channelKey)
        val limit = Runnable { runCatching { socket.close() } }
        Talks.main.postDelayed(limit, DELIVERY_SECONDS * 1000)
        try {
            val wanted = Vault.isWanted(this)
            // in this order: a change between the two is seen by the second, or by keep
            val have = if (wanted) Vault.sealed(this) else null
            // only a computer brings a newer app
            val asks = !computer.isPhone && computer.address == "" && Update.isAsked(this)
            delivery.answer(wanted, wanted && Vault.isNewsFor(this, computer), have, BuildConfig.VERSION_NAME, asks)
            if (asks) Update.told(this, computer.name)
            if (!wanted) return
            var isSame = false
            val data = delivery.receive(have) { isSame = true; Vault.markCame(this, computer, have!!) }
            if (data == null) {
                if (!isSame) Vault.markGiven(this, computer, have!!)
                return
            }
            when (Vault.keep(this, data, have, computer) { store.findAny(computer.id) != null }) {
                Vault.Kept.Yes -> Unit
                Vault.Kept.No -> return
                Vault.Kept.Offered -> {
                    delivery.refuse()
                    Talks.main.post { Talks.vaultArrived?.invoke() }
                    return
                }
            }
            delivery.confirmStored()
            // the ones that are near get it right away
            Talks.tellAll("changed", computer.mark)
            Talks.main.post { Talks.vaultArrived?.invoke() }
        } finally {
            Talks.main.removeCallbacks(limit)
        }
    }

    /** The files of attachments: the computer brings what is missing here and takes what it lacks. */
    private fun swapFiles(wire: Wire, first: ByteArray, socket: Closeable, computer: Store.Computer) {
        val delivery = Delivery(wire, first, computer.channelKey)
        val limit = Runnable { runCatching { socket.close() } }
        Talks.main.postDelayed(limit, DELIVERY_SECONDS * 1000)
        // many files take long: the line is cut only when nothing moves for a while
        var lastMove = 0L
        val moved = {
            val now = SystemClock.uptimeMillis()
            if (now - lastMove > 5000) {
                lastMove = now
                Talks.main.removeCallbacks(limit)
                Talks.main.postDelayed(limit, DELIVERY_SECONDS * 1000)
            }
        }
        val syncing = Talks.doing
        fun tell(text: String) {
            Talks.doing = text
            Talks.changed()
        }
        try {
            delivery.answerFiles(if (Vault.isWanted(this)) Vault.fileIds(this) else emptyList())
            val list = delivery.receiveFileList()
            repeat(list.coming) { n ->
                tell("Files from ${computer.name}: ${n + 1} of ${list.coming}")
                val (id, data) = delivery.receivePart(n, moved)
                if (Vault.isWanted(this)) Vault.keepFile(this, id, data)
            }
            list.wanted.forEachIndexed { n, id ->
                tell("Files to ${computer.name}: ${n + 1} of ${list.wanted.size}")
                delivery.sendPart(n, id, Vault.fileData(this, id), moved)
            }
            tell(syncing)
            if (Vault.isWanted(this)) Vault.dropOldFiles(this, list.named)
            delivery.confirmStored()
        } finally {
            Talks.main.removeCallbacks(limit)
        }
    }

    private fun receiveApp(wire: Wire, first: ByteArray, socket: Closeable, computer: Store.Computer) {
        val delivery = Delivery(wire, first, computer.channelKey)
        val limit = Runnable { runCatching { socket.close() } }
        Talks.main.postDelayed(limit, APP_SECONDS * 1000)
        try {
            delivery.answerApp(BuildConfig.VERSION_NAME)
            if (BuildConfig.PLAY) {
                delivery.refuse()
                return
            }
            val version = Update.keep(this, delivery.receive(null) ?: return)
            if (version == null) {
                delivery.refuse()
                return
            }
            delivery.confirmStored()
            offer(version)
        } finally {
            Talks.main.removeCallbacks(limit)
        }
    }

    private fun offer(version: String) {
        val intent = Intent(this, UpdateActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        if (Talks.onScreen > 0) {
            startActivity(intent)
            return
        }
        val open = PendingIntent.getActivity(this, 2, intent, PendingIntent.FLAG_IMMUTABLE)
        notifications.notify(
            3, Notification.Builder(this, UPDATES).setSmallIcon(R.drawable.ic_key).setContentTitle("Agneta $version is here")
                .setContentText("Tap to install it.").setContentIntent(open).setAutoCancel(true).build()
        )
    }

    private fun unlock(wire: Wire, first: ByteArray, input: InputStream) {
        val computer = computerOf(wire, UnlockRequest.idOf(first)) ?: return
        val request = UnlockRequest(wire, first, computer.channelKey)
        // The key for it went when the fingerprints changed. The answer is no
        // at once, so that the computer does not wait a minute for nothing,
        // and the phone says why.
        if (!computer.hasKey) {
            request.refuse()
            explainLost(computer)
            return
        }
        val ask = Ask(request.number, computer)
        // two computers at the same moment: the first one has the screen, and the other is told no
        synchronized(Talks) {
            if (Talks.ask != null) return request.refuse()
            Talks.ask = ask
        }
        try {
            show(ask)
            // the computer sends nothing more; when it gives up, reading ends
            thread(name = "watch") { runCatching { input.read() }; ask.answer.complete(null) }
            val secret = runCatching { ask.answer.get(ASK_SECONDS, TimeUnit.SECONDS) }.getOrNull()
            try {
                if (secret == null || store.find(computer.id) == null) request.refuse() else request.answer(secret)
            } finally {
                secret?.fill(0)
            }
        } finally {
            synchronized(Talks) { Talks.ask = null }
            notifications.cancel(2)
            Talks.main.post { Talks.askGone?.invoke() }
        }
    }

    private fun explainLost(computer: Store.Computer) {
        val intent = Intent(this, AskActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK).putExtra(AskActivity.LOST, computer.mark)
        if (Talks.onScreen > 0) return startActivity(intent)
        val open = PendingIntent.getActivity(this, 3, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        notifications.notify(
            4, Notification.Builder(this, LOUD).setSmallIcon(R.drawable.ic_key).setContentTitle("This phone cannot unlock ${computer.name} right now")
                .setContentText("Tap to see why.").setContentIntent(open).setAutoCancel(true).build()
        )
    }

    private fun show(ask: Ask) {
        val intent = Intent(this, AskActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val open = PendingIntent.getActivity(this, 1, intent, PendingIntent.FLAG_IMMUTABLE)
        notifications.notify(
            2, Notification.Builder(this, LOUD).setSmallIcon(R.drawable.ic_key).setContentTitle("Unlock Agneta on ${ask.computer.name}?")
                .setContentText("Number ${ask.number}. Tap to use your fingerprint or face.").setCategory(Notification.CATEGORY_CALL)
                .setContentIntent(open).setFullScreenIntent(open, true).setAutoCancel(true).setTimeoutAfter(ASK_SECONDS * 1000).build()
        )
        // with the app on the screen no tap is needed
        if (Talks.onScreen > 0) startActivity(intent)
    }

    companion object {
        private const val TAG = "Agneta"
        private const val QUIET = "quiet"
        private const val LOUD = "ask"
        private const val UPDATES = "updates"
        private const val ASK_SECONDS = 60L
        /** How long a computer waits while the phone talks with another. */
        private const val TURN_SECONDS = 20L
        private const val LAST_WORDS_SECONDS = 15L
        private const val PAIRING_SECONDS = 180L
        private const val DELIVERY_SECONDS = 300L
        private const val APP_SECONDS = 600L
        private const val MOST_BROKEN_OFF = 5

        /** The desktop looks for this service on the phones it knows. */
        val SERVICE: UUID = UUID.fromString("a6e0b1f2-5c1d-4d0e-9b57-41474e455441")
        /** For the line that stays open: one service takes one connection from a computer. */
        val HOLD_SERVICE: UUID = UUID.fromString("a6e0b1f3-5c1d-4d0e-9b57-41474e455441")
        /** Another phone calls this one, without a pairing in Android. */
        val PHONE_SERVICE: UUID = UUID.fromString("a6e0b1f4-5c1d-4d0e-9b57-41474e455441")

        fun start(context: Context) {
            if (context.checkSelfPermission(android.Manifest.permission.BLUETOOTH_CONNECT) == PackageManager.PERMISSION_GRANTED)
                context.startForegroundService(Intent(context, ListenService::class.java))
        }

        fun stop(context: Context) {
            context.stopService(Intent(context, ListenService::class.java))
        }
    }
}

/** Listens again after a restart of the phone or an update of the app. */
class StartReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_MY_PACKAGE_REPLACED) Update.remove(context)
        if (intent.action in listOf(Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED) && Store(context).isPaired)
            ListenService.start(context)
    }
}
