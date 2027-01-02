package us.tonystone.agneta

import android.Manifest
import android.annotation.SuppressLint
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import java.util.concurrent.Executors

/**
 * Agneta Anywhere: the phone is a Bluetooth keyboard for a computer that needs
 * nothing of Agneta. Android lets go of it as soon as the app is out of sight,
 * and so does the page that uses it.
 */
@SuppressLint("MissingPermission")  // type() asks for them
class Keyboard(private val activity: Activity, private val ask: (AlertDialog.Builder) -> Unit) {
    private class Wish(val name: String, val text: String)

    private val main = Handler(Looper.getMainLooper())
    private val adapter: BluetoothAdapter? get() = activity.getSystemService(BluetoothManager::class.java)?.adapter
    private val typist = Executors.newSingleThreadExecutor()
    private var profile: BluetoothHidDevice? = null
    private var ready = false
    @Volatile private var computer: BluetoothDevice? = null
    /** The one that was picked. Another one that calls is sent away. */
    private var picked: BluetoothDevice? = null
    /** A computer that does not know the phone yet may call. */
    private var open = false
    private var wish: Wish? = null
    /** A new computer is wanted, with nothing to type yet. */
    private var pairing = false
    @Volatile private var capsLock = false
    /** Where the reader agreed to a weak connection, until it ends. */
    private var weakAccepted: BluetoothDevice? = null
    private val agreed = activity.getSharedPreferences("anywhere", Activity.MODE_PRIVATE)

    private val late = Runnable {
        if (computer == null && picked != null) {
            val name = nameOf(picked!!)
            picked = null
            wish = null
            say("$name did not answer", "Is it on, with Bluetooth? If it was paired with this phone before, but not as a keyboard, " +
                "remove the pairing in the Bluetooth settings of both, then choose \"Pair a new computer\" here.")
        }
    }
    private val noAnswer = Runnable { if (!ready) notPossible() }

    /** Types it where the cursor is on the computer. With other, another computer is picked first. */
    fun type(name: String, text: String, other: Boolean = false) {
        if (text.any { Keys.of(it) == null }) {
            say("$name cannot be typed", "It has a character that is not on an American keyboard. Copy it instead.")
            return
        }
        pairing = false
        wish = Wish(name, text)
        start(other)
    }

    /** Pairs with one more computer. Those that know the phone already stay as they are. */
    fun addComputer() {
        pairing = true
        wish = null
        start(false)
    }

    private fun start(other: Boolean) {
        val missing = PERMISSIONS.filter { activity.checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        when {
            missing.isNotEmpty() -> activity.requestPermissions(missing.toTypedArray(), CODE)
            adapter?.isEnabled != true -> say("Bluetooth is off", "Turn it on first.")
            !ready -> begin()
            pairing -> beFound()
            other -> {
                computer?.let { profile?.disconnect(it) }
                computer = null
                pick()
            }
            computer == null -> pick()
            else -> grant()
        }
    }

    fun permissionsAnswered(code: Int) {
        if (code != CODE) return
        if (wish == null && !pairing) return
        if (PERMISSIONS.all { activity.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED }) start(false)
        else say("Not allowed", "Without the permission for nearby devices the phone cannot be a keyboard. $ALLOW_IT")
    }

    fun discoverableAnswered(code: Int, result: Int) {
        if (code != CODE) return
        open = result > 0
        if (open) say("Waiting for the computer", "Add \"${adapter?.name}\" in its Bluetooth settings now. Keep Agneta open here until it says that it is connected.")
    }

    fun letGo() {
        main.removeCallbacks(late)
        main.removeCallbacks(noAnswer)
        wish = null
        pairing = false
        picked = null
        open = false
        val mine = profile ?: return
        val there = computer
        computer = null
        there?.let { runCatching { mine.sendReport(it, Keys.ID, NOTHING); mine.disconnect(it) } }
        ready = false
        profile = null
        runCatching { mine.unregisterApp() }
        runCatching { adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, mine) }
    }

    private fun say(title: String, text: String) = ask(AlertDialog.Builder(activity).setTitle(title).setMessage(text).setPositiveButton("OK", null))

    private fun notPossible() {
        letGo()
        say("Not possible on this phone", "This phone cannot act as a Bluetooth keyboard.")
    }

    private fun begin() {
        main.removeCallbacks(noAnswer)
        main.postDelayed(noAnswer, 5000)
        if (profile != null) return
        val listener = object : BluetoothProfile.ServiceListener {
            override fun onServiceConnected(kind: Int, proxy: BluetoothProfile) {
                val mine = proxy as BluetoothHidDevice
                profile = mine
                val about = BluetoothHidDeviceAppSdpSettings("Agneta", "Types passwords", "Agneta", BluetoothHidDevice.SUBCLASS1_KEYBOARD, Keys.DESCRIPTION)
                if (!mine.registerApp(about, null, null, { main.post(it) }, answers)) notPossible()
            }

            override fun onServiceDisconnected(kind: Int) = letGo()
        }
        if (adapter?.getProfileProxy(activity, listener, BluetoothProfile.HID_DEVICE) != true) notPossible()
    }

    private val answers = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(device: BluetoothDevice?, registered: Boolean) {
            if (profile == null || ready == registered) return
            ready = registered
            main.removeCallbacks(noAnswer)
            if (registered && pairing) beFound() else if (registered && wish != null) pick()
            if (!registered) letGo()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> connected(device)
                BluetoothProfile.STATE_DISCONNECTED -> if (device == computer) {
                    computer = null
                    toast("${nameOf(device)} is no longer connected")
                }
            }
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, size: Int) {
            profile?.replyReport(device, type, id, ByteArray(if (type == BluetoothHidDevice.REPORT_TYPE_OUTPUT) 1 else Keys.SIZE))
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            profile?.reportError(device, BluetoothHidDevice.ERROR_RSP_SUCCESS)
            lights(data)
        }

        override fun onInterruptData(device: BluetoothDevice, id: Byte, data: ByteArray) = lights(data)
    }

    private fun lights(data: ByteArray) {
        if (data.isNotEmpty()) capsLock = data.last().toInt() and 2 != 0
    }

    private fun connected(device: BluetoothDevice) {
        if (device != picked && !open) {
            profile?.disconnect(device)
            return
        }
        main.removeCallbacks(late)
        capsLock = false
        computer = device
        weakAccepted = null
        if (device == picked) {
            // the computer needs a moment to take it as a keyboard
            main.postDelayed({ if (computer == device) grant() }, 1000)
        } else {
            wish = null
            say("Connected to ${nameOf(device)}", "Put the cursor into the box there, then open a login here and tap the keyboard beside what you want typed. Hold that button to choose another computer.")
        }
        picked = null
        open = false
    }

    private fun beFound() {
        pairing = false
        wish = null
        computer?.let { profile?.disconnect(it) }
        computer = null
        ask(AlertDialog.Builder(activity).setTitle("Pair a new computer").setNegativeButton("Cancel", null)
            .setMessage("This phone becomes a keyboard for it. Nothing is installed there, and the computers you already use stay paired.\n\n" +
                "1. Let the phone be visible, which Android asks next.\n" +
                "2. On the computer, open the Bluetooth settings, add a device and choose \"${adapter?.name}\".\n" +
                "3. Compare the number both show.\n\n" +
                "Pair it from here, not from the phone's Bluetooth settings, or the computer does not see a keyboard.")
            .setPositiveButton("Next") { _, _ ->
                activity.startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 180), CODE)
            })
    }

    private fun pick() {
        val known = adapter?.bondedDevices.orEmpty()
            .filter { it.bluetoothClass?.majorDeviceClass in listOf(BluetoothClass.Device.Major.COMPUTER, BluetoothClass.Device.Major.UNCATEGORIZED) }.sortedBy(::nameOf)
        val names = known.map(::nameOf) + "Pair a new computer..."
        ask(AlertDialog.Builder(activity).setTitle("Type on which computer?").setNegativeButton("Cancel", null).setItems(names.toTypedArray()) { _, which ->
            val device = known.getOrNull(which)
            if (device == null) {
                beFound()
            } else {
                picked = device
                toast("Connecting to ${nameOf(device)}...")
                main.postDelayed(late, 15000)
                if (profile?.connect(device) != true) {
                    main.removeCallbacks(late)
                    late.run()
                }
            }
        })
    }

    /** Types what was asked for, once the reader knows what Bluetooth is worth. */
    private fun grant() {
        val now = wish ?: return
        val device = computer ?: return
        wish = null
        val line = lineTo(device)
        when {
            line == Line.OPEN || device.bondState != BluetoothDevice.BOND_BONDED ->
                say("Not typed", "The connection to ${nameOf(device)} is not encrypted. Remove the pairing in the Bluetooth settings of both, then pair them again.")
            line == Line.WEAK && device != weakAccepted ->
                warn(device, "Android reports an older, weaker encryption for this connection. $WARNING") { weakAccepted = device; send(now, device) }
            line != Line.WEAK && !agreed.getBoolean(device.address, false) ->
                warn(device, WARNING) { agreed.edit().putBoolean(device.address, true).apply(); send(now, device) }
            else -> send(now, device)
        }
    }

    private fun warn(device: BluetoothDevice, text: String, go: () -> Unit) =
        ask(AlertDialog.Builder(activity).setTitle("Type on ${nameOf(device)}?").setMessage(text).setNegativeButton("Cancel", null).setPositiveButton("Type it") { _, _ -> go() })

    private enum class Line { UNKNOWN, OPEN, WEAK, GOOD }

    /** What Android tells of the encryption, which it does from 16 QPR2 on. The call is newer than the SDK this is built with. */
    private fun lineTo(device: BluetoothDevice): Line = runCatching {
        val status = BluetoothDevice::class.java.getMethod("getEncryptionStatus", Int::class.java).invoke(device, BluetoothDevice.TRANSPORT_BREDR) ?: return Line.OPEN
        fun value(name: String) = status.javaClass.getMethod(name).invoke(status) as Int
        if (value("getAlgorithm") == AES && value("getKeySize") == 16) Line.GOOD else Line.WEAK
    }.getOrDefault(Line.UNKNOWN)

    private fun send(now: Wish, device: BluetoothDevice) {
        val mine = profile ?: return
        typist.execute {
            val done = now.text.all { press(mine, device, it) }
            settle(mine, device)
            main.post { if (done) toast("${now.name} typed on ${nameOf(device)}") else say("Typing stopped", "Only part of it was typed on ${nameOf(device)}. Clear the box there and try again.") }
        }
    }

    private fun press(mine: BluetoothHidDevice, device: BluetoothDevice, letter: Char): Boolean {
        var key = Keys.of(letter) ?: return false
        if (capsLock && letter.isLetter()) key = key.copy(shift = !key.shift)
        val down = ByteArray(Keys.SIZE)
        down[0] = if (key.shift) 2 else 0
        down[2] = key.code.toByte()
        val pressed = send(mine, device, down)
        // Let go of twice, and also when the press failed: a busy connection loses a report
        // while Android says it was sent, and the computer would go on typing the key by itself.
        val up = send(mine, device, NOTHING)
        return pressed && up && send(mine, device, NOTHING)
    }

    /** Lets go of every key a few more times, as by then a busy connection is free again. */
    private fun settle(mine: BluetoothHidDevice, device: BluetoothDevice) {
        for (pause in longArrayOf(40, 120, 300)) {
            Thread.sleep(pause)
            if (device == computer) mine.sendReport(device, Keys.ID, NOTHING)
        }
    }

    private fun send(mine: BluetoothHidDevice, device: BluetoothDevice, report: ByteArray): Boolean {
        repeat(50) {
            if (device != computer) return false
            val sent = mine.sendReport(device, Keys.ID, report)
            Thread.sleep(if (sent) 15 else 20)
            if (sent) return true
        }
        return false
    }

    private fun nameOf(device: BluetoothDevice) = device.alias ?: device.name ?: "The computer"

    private fun toast(text: String) = Toast.makeText(activity, text, Toast.LENGTH_SHORT).show()

    private companion object {
        const val CODE = 41
        const val AES = 2
        val NOTHING = ByteArray(Keys.SIZE)
        const val WARNING = "Only Bluetooth protects what is typed, as with any Bluetooth keyboard. Agneta's own encryption does not work here. " +
            "Somebody close by with the right equipment could perhaps read along, and the computer itself sees all of it.\n\n" +
            "Do it only on a computer you trust, and not with the logins that matter most."
        val PERMISSIONS = listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_ADVERTISE)
    }
}

/** An American keyboard, in the numbers of the USB standard. */
object Keys {
    data class Key(val code: Int, val shift: Boolean)

    const val ID = 1
    const val SIZE = 8

    private const val PLAIN = "abcdefghijklmnopqrstuvwxyz1234567890"
    private const val SHIFTED = "ABCDEFGHIJKLMNOPQRSTUVWXYZ!@#$%^&*()"
    private const val FIRST = 4
    private val signs = mapOf(45 to "-_", 46 to "=+", 47 to "[{", 48 to "]}", 49 to "\\|", 51 to ";:", 52 to "'\"", 53 to "`~", 54 to ",<", 55 to ".>", 56 to "/?")

    /** Null for what is not on it. Enter and Tab are left out, as they would leave the box. */
    fun of(letter: Char): Key? {
        if (letter == ' ') return Key(44, false)
        PLAIN.indexOf(letter).let { if (it >= 0) return Key(FIRST + it, false) }
        SHIFTED.indexOf(letter).let { if (it >= 0) return Key(FIRST + it, true) }
        return signs.firstNotNullOfOrNull { (code, both) -> both.indexOf(letter).takeIf { it >= 0 }?.let { Key(code, it == 1) } }
    }

    /** What a keyboard says about itself: modifiers, six keys, and the lights it gets back. */
    val DESCRIPTION = intArrayOf(
        0x05, 0x01, 0x09, 0x06, 0xA1, 0x01, 0x85, ID,
        0x05, 0x07, 0x19, 0xE0, 0x29, 0xE7, 0x15, 0x00, 0x25, 0x01, 0x75, 0x01, 0x95, 0x08, 0x81, 0x02,
        0x95, 0x01, 0x75, 0x08, 0x81, 0x01,
        0x05, 0x08, 0x19, 0x01, 0x29, 0x05, 0x95, 0x05, 0x75, 0x01, 0x91, 0x02, 0x95, 0x01, 0x75, 0x03, 0x91, 0x01,
        0x05, 0x07, 0x19, 0x00, 0x29, 0x65, 0x15, 0x00, 0x25, 0x65, 0x95, 0x06, 0x75, 0x08, 0x81, 0x00,
        0xC0
    ).map { it.toByte() }.toByteArray()
}
