package us.tonystone.agneta

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.SystemClock
import android.text.format.DateUtils
import android.view.View
import android.view.WindowManager
import android.widget.EditText
import android.widget.PopupMenu
import java.io.Closeable
import java.io.IOException
import java.util.concurrent.CompletableFuture
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/**
 * The people shared groups go to, and the groups. Another person's phone is
 * never paired in Android's settings and never gets the vault: only the
 * groups that are shared with that person, when the two sync.
 */
class PeopleActivity : Activity() {
    private lateinit var people: People
    private var dialog: AlertDialog? = null
    /** A connection is being made; the list is not shown meanwhile. */
    private var connecting = false
    @Volatile private var stopped = true
    @Volatile private var line: Closeable? = null
    private var answer: CompletableFuture<Boolean>? = null
    private val whenLocked: () -> Unit = { finish() }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        Talks.app = applicationContext
        people = People(this)
        if (Vault.entries == null) return finish()
        Vault.onLock += whenLocked
    }

    override fun onStart() {
        super.onStart()
        Talks.onScreen++
        Vault.cameBack()
        People.changed = { if (!connecting && !isFinishing) show(if (said.startsWith("Connected.") && Vault.groups.size != groupsThen) "" else said) }
        Talks.vaultArrived = People.changed
        if (Vault.entries == null) finish() else if (!connecting) show("")
    }

    override fun onStop() {
        super.onStop()
        People.changed = null
        Talks.onScreen--
        Vault.left()
    }

    override fun onDestroy() {
        Vault.onLock -= whenLocked
        endConnecting()
        dialog?.dismiss()
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (connecting) back("") else finish()
    }

    private fun ask(question: AlertDialog.Builder) {
        dialog?.dismiss()
        dialog = question.show()
    }

    private var said = ""

    /** How many groups there were when the notice about a new person went up. */
    private var groupsThen = 0

    /** What a group holds, the ones in the trash too: they are still in its file. */
    private fun entriesOf(group: Group) = (Vault.entries.orEmpty() + Vault.trash).count { it.shared == group.id }

    private fun show(words: String) {
        said = words
        val page = SettingsPage(this, "Sharing", ::finish)
        val groups = Vault.groups
        val all = people.all
        val everything = Vault.entries.orEmpty() + Vault.trash
        if (words != "") page.notice(words)

        page.section("Shared groups")
        for (group in groups) {
            val with = all.filter { it.shares(group) }.joinToString(", ") { it.name }
            val count = Vault.entries.orEmpty().count { it.shared == group.id }
            val menu: (View) -> Unit = { anchor ->
                PopupMenu(this, anchor).run {
                    // who got a group from somebody passes it to nobody, its maker decides who has it;
                    // and stopping it here could not be turned back, so removing the group is the way out
                    if (group.mine) for (person in all)
                        menu.add(if (person.shares(group)) "Stop sharing with ${person.name}" else "Share with ${person.name}").setOnMenuItemClickListener {
                            setShared(person, group, !person.shares(group)); true
                        }
                    if (!group.mine) menu.add("Only the person who made it can share it").isEnabled = false
                    else if (all.isEmpty()) menu.add("Connect a person first (below)").isEnabled = false
                    menu.add("Remove this group...").setOnMenuItemClickListener { removeGroup(group); true }
                    show()
                }
            }
            page.row(group.name, (if (count == 1) "1 entry" else "$count entries") + "  ·  " + (if (!group.mine) "from " + (if (with == "") "somebody else" else with) else if (with == "") "shared with nobody yet" else "shared with $with"), icon = R.drawable.ic_key, more = menu, click = menu)
        }
        page.row("New shared group", "For example Family. You put entries in it, then choose who gets it", SettingsPage.Look.Action, R.drawable.ui_add) { newGroup() }
        page.footnote("To put an entry in a group, hold your finger on it in the list and choose \"Share...\". Only what you put in a group is shared. Everything else in your vault, the trash too, stays with you.")

        page.section("People")
        val now = System.currentTimeMillis()
        for (person in all) {
            val waiting = person.waiting(everything)
            val note = People.notes[person.mark] ?: ""
            val menu: (View) -> Unit = { anchor ->
                PopupMenu(this, anchor).run {
                    menu.add("Sync now").setOnMenuItemClickListener { sync(person); true }
                    for (group in groups) if (group.mine)
                        menu.add(if (person.shares(group)) "Stop sharing ${group.name}" else "Share ${group.name}").setOnMenuItemClickListener {
                            setShared(person, group, !person.shares(group)); true
                        }
                    menu.add("Rename...").setOnMenuItemClickListener { askName(person, false); true }
                    menu.add("Forget...").setOnMenuItemClickListener { forget(person); true }
                    show()
                }
            }
            val detail = when {
                person.groups.isEmpty() -> "Nothing shared yet. Tap to choose a group"
                waiting == 1 -> "1 change not shared with them yet. Tap to sync"
                waiting > 1 -> "$waiting changes not shared with them yet. Tap to sync"
                person.syncedAt > 0 -> "Up to date, synced " + DateUtils.getRelativeTimeSpanString(person.syncedAt, now, DateUtils.MINUTE_IN_MILLIS)
                else -> "Tap to sync"
            }
            page.row(person.name, if (note != "" && waiting > 0) note else detail, icon = R.drawable.ic_phone_on, dot = person.groups.isNotEmpty() && waiting == 0, more = menu) {
                if (person.groups.isEmpty()) menu(it) else sync(person)
            }
        }
        page.row("Connect a person", "The other person taps \"Let a person connect\"", SettingsPage.Look.Action, R.drawable.ui_add) { connect() }
        page.row("Let a person connect", "The other person taps \"Connect a person\"", SettingsPage.Look.Action, R.drawable.ui_add) { letConnect() }
        page.footnote("Both phones show a number, which has to be the same. The phones are not paired in Android's settings, and a person never gets your vault: only the groups you share with them.\n\n" +
            "Shared entries go over when the two of you are together and one taps the other's name here, with Agneta unlocked on both phones. The last change to an entry wins, and its earlier values are kept in the entry.")
        setContentView(page.view)
    }

    private fun newGroup() {
        val edit = EditText(this).apply { hint = "Family"; setSingleLine() }
        ask(AlertDialog.Builder(this).setTitle("Name of the group").setView(edit)
            .setPositiveButton("Make it") { _, _ ->
                val name = edit.text.toString().trim().ifEmpty { "Family" }
                Vault.newGroup(this, name) { problem -> show(problem ?: "\"$name\" is there. Hold your finger on an entry in the list to share it, and choose below who gets the group.") }
            }.setNegativeButton("Cancel", null))
    }

    private fun setShared(person: People.Person, group: Group, shared: Boolean) {
        if (shared) {
            people.share(person, group.id, true)
            return show("${person.name} gets \"${group.name}\" with the next sync. Tap their name when you are together.")
        }
        ask(AlertDialog.Builder(this).setTitle("Stop sharing \"${group.name}\" with ${person.name}?")
            .setMessage("They get no more changes from you. What they already have stays on their phone; Agneta cannot take it back. Change the passwords they should no longer know.")
            .setPositiveButton("Stop sharing") { _, _ -> people.share(person, group.id, false); show("") }.setNegativeButton("Cancel", null))
    }

    private fun removeGroup(group: Group) {
        val count = entriesOf(group)
        val live = Vault.entries.orEmpty().count { it.shared == group.id }
        // on another phone of one's own a group has its key and not its entries, and
        // removing it here would take the key from the phone that holds them
        if (group.mine && Vault.groupData(group) == null)
            return show("The entries of \"${group.name}\" are on another phone of yours. Remove the group there.")
        if (group.mine && live > 0) return show("\"${group.name}\" still has entries. Take them back first: hold your finger on each one in the list and choose \"Stop sharing\".")
        if (group.mine && count > 0) return show("\"${group.name}\" still has entries in the trash. Restore them or delete them for good first, under Trash in the menu of the list.")
        ask(AlertDialog.Builder(this).setTitle("Remove \"${group.name}\"?")
            .setMessage(if (count > 0) "Its entries are no longer on this phone then. The others keep them." else "The group is removed from this phone.")
            .setPositiveButton("Remove") { _, _ ->
                Vault.dropGroup(this, group) { problem ->
                    if (problem == null) people.dropGroup(group.id)
                    show(problem ?: "")
                }
            }.setNegativeButton("Cancel", null))
    }

    private fun sync(person: People.Person) {
        show("Syncing with ${person.name}...")
        People.sync(this, person) { words -> if (!isFinishing && !connecting) show(words) }
    }

    private fun askName(person: People.Person, isNew: Boolean) {
        val edit = EditText(this).apply { setText(person.name); setSingleLine(); selectAll() }
        ask(AlertDialog.Builder(this).setTitle(if (isNew) "Who is this?" else "Name of this person").setView(edit)
            .setMessage(if (isNew) "The phone gave this name. Put the person's name here; only this phone uses it." else "Only this phone uses it.")
            .setPositiveButton("OK") { _, _ ->
                people.rename(person, edit.text.toString())
                groupsThen = Vault.groups.size
                show(if (isNew) "Connected. Now choose which group they get: tap their name." else "")
            }.setOnCancelListener { show("") })
    }

    private fun forget(person: People.Person) = ask(AlertDialog.Builder(this).setTitle("Forget ${person.name}?")
        .setMessage("The two phones no longer sync. They keep the shared entries they have.")
        .setPositiveButton("Forget") { _, _ -> people.forget(person); show("") }.setNegativeButton("Cancel", null))

    // Connecting. One phone waits and is visible for two minutes, the other
    // looks for phones and asks each one it sees.

    private var wants = 0

    private fun allowed(vararg permissions: String, again: Int): Boolean {
        val missing = permissions.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) return true
        if (wants == again) {
            wants = 0
            show("Without the permission for nearby devices the phones cannot find each other. $ALLOW_IT")
        } else {
            wants = again
            requestPermissions(missing.toTypedArray(), again)
        }
        return false
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<out String>, results: IntArray) {
        if (code == 1) connect() else if (code == 2) letConnect()
    }

    private fun begin(): Screen {
        endConnecting()
        connecting = true
        stopped = false
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        return Screen(this).also { setContentView(it.view) }
    }

    /** For the phone that waits: nobody came while it could be found. */
    private val tooLate = Runnable { if (People.waiting != null && answer == null && connecting) back("Nobody connected in time. Try again.") }

    private fun endConnecting() {
        stopped = true
        Talks.main.removeCallbacks(tooLate)
        People.waiting = null
        People.paired = null
        answer?.complete(false)
        answer = null
        runCatching { line?.close() }
        line = null
    }

    /** Back to the list, with words about how it went. */
    private fun back(words: String) = runOnUiThread {
        val was = connecting
        endConnecting()
        connecting = false
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (was && !isFinishing) show(words)
    }

    private fun connect() {
        if (!allowed(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN, again = 1)) return
        wants = 0
        val adapter = getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter?.isEnabled != true && !BuildConfig.DEBUG) return show("Bluetooth is off. Turn it on first.")
        val screen = begin()
        screen.title("Looking for the other person's phone")
        screen.text("Ask them to open Agneta, choose \"Sharing\" in the menu, then \"Let a person connect\", and to allow their phone to be visible.")
        screen.text("Keep the phones close to each other. This can take a minute.")
        screen.button("Cancel") { back("") }
        thread(name = "person-connect") {
            val until = SystemClock.elapsedRealtime() + WAIT_MS
            while (!stopped && SystemClock.elapsedRealtime() < until) {
                // an emulator has no Bluetooth; the test build reaches another one over TCP
                val near = (if (BuildConfig.DEBUG) listOf("tcp:10.0.2.2:47321") else emptyList()) + (if (adapter?.isEnabled == true) PhoneSync.near(this, adapter) else emptyList())
                for (address in near) {
                    if (stopped) return@thread
                    try {
                        val (open, wire) = PhoneSync.connect(this, address)
                        line = open
                        val pairing = CallPairing(wire, Store(this).ownName, PERSON_PAIRING, 'Q')
                        runOnUiThread { if (!stopped) compare(screen, pairing, address) }
                        return@thread
                    } catch (_: IOException) {
                        // no Agneta there, or it is not waiting for a person
                        runCatching { line?.close() }
                    }
                }
                Thread.sleep(2000)
            }
            if (!stopped) back("The other phone was not found. It has to show \"Waiting for the other person\" in Agneta.")
        }
    }

    private fun compare(screen: Screen, pairing: CallPairing, address: String) {
        screen.clear()
        screen.title("Does ${pairing.phone} show this number?")
        screen.number(pairing.number.chunked(3).joinToString(" "))
        screen.text("If it does, nobody sits between the two phones. This person gets only the groups you share with them, never your vault.")
        screen.button("Yes, it is the same") {
            // the number stays: the other phone still asks about it
            screen.answered("Now confirm it on ${pairing.phone}.") { back("") }
            thread(name = "person-connect") {
                val unused = Crypto.random(Crypto.SECRET)
                try {
                    val id = Crypto.random(Crypto.ID)
                    pairing.sendSecret(id, unused)
                    val person = people.save(pairing.phone, id, pairing.channelKey, address)
                    runCatching { line?.close() }
                    runOnUiThread { ListenService.start(this); connected(person) }
                } catch (_: Exception) {
                    back("${pairing.phone} did not finish it, so nobody was connected. Try again.")
                }
            }
        }
        screen.button("No, it differs") { back("The numbers were different, so nobody was connected. Try again.") }
        screen.button("Cancel") { back("") }
    }

    private fun connected(person: People.Person) {
        endConnecting()
        connecting = false
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        show("")
        askName(person, true)
    }

    private fun letConnect() {
        if (!allowed(Manifest.permission.BLUETOOTH_CONNECT, again = 2)) return
        wants = 0
        val adapter = getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter?.isEnabled != true && !BuildConfig.DEBUG) return show("Bluetooth is off. Turn it on first.")
        ListenService.start(this)
        val screen = begin()
        screen.title("Waiting for the other person")
        screen.text("On their phone: Agneta, \"Sharing\" in the menu, then \"Connect a person\". Keep the phones close to each other.")
        screen.text("This phone can be found for two minutes.")
        screen.button("Cancel") { back("") }
        People.waiting = { pairing ->
            val mine = CompletableFuture<Boolean>()
            runOnUiThread {
                if (stopped) return@runOnUiThread Unit.also { mine.complete(false) }
                answer = mine
                screen.clear()
                screen.title("Does ${pairing.computer} show this number?")
                screen.number(pairing.number.chunked(3).joinToString(" "))
                screen.text("If it does, nobody sits between the two phones. This person gets only the groups you share with them, never your vault.")
                screen.button("Yes, it is the same") {
                    screen.answered("Now confirm it on ${pairing.computer}.") { back("") }
                    mine.complete(true)
                }
                screen.button("No, it differs") { mine.complete(false); back("The numbers were different, so nobody was connected. Try again.") }
                screen.button("Cancel") { mine.complete(false); back("") }
            }
            runCatching { mine.get(WAIT_MS, TimeUnit.MILLISECONDS) }.getOrDefault(false)
        }
        People.paired = { id -> people.find(id)?.let(::connected) }
        // as long as Android keeps the phone visible; after that nobody can find it
        Talks.main.postDelayed(tooLate, VISIBLE_MS)
        // the other phone finds this one by looking, as the two are not paired in Android
        if (adapter?.isEnabled == true)
            runCatching { startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120), 7) }
    }

    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        if (code == 7 && result == RESULT_CANCELED && connecting) back("The other phone cannot find this one unless it is visible. Try again and allow it.")
    }

    private companion object {
        const val WAIT_MS = 180_000L
        const val VISIBLE_MS = 120_000L
    }
}
