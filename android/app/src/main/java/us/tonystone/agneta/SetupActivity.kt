package us.tonystone.agneta

import android.Manifest
import android.app.Activity
import android.app.AlertDialog
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.content.Intent
import android.content.pm.PackageManager
import android.hardware.biometrics.BiometricManager
import android.net.Uri
import android.os.Bundle
import android.os.CancellationSignal
import android.provider.Settings
import android.text.format.DateUtils
import android.view.View
import android.view.WindowManager
import android.widget.EditText
import android.widget.PopupMenu
import android.widget.Toast
import java.util.concurrent.CompletableFuture
import kotlin.concurrent.thread

/** The first screen while there is no vault, the settings, and pairing. */
class SetupActivity : Activity() {
    private lateinit var screen: Screen
    private lateinit var store: Store
    private var waiting = false
    /** Whether the passwords were on this phone when the settings were last drawn. */
    private var fileHere = false
    /** What was just said stays when they come, and the page says that they came. */
    private val arrived: () -> Unit = {
        if (!waiting) showStart(when {
            fileHere || !Vault.exists(this) -> said
            said == "" || said == COMING -> "Your passwords are here."
            else -> "$said\n\nYour passwords are here now."
        })
    }
    /** The rows say which computers are connected and what goes over the air; what was just said stays meanwhile. */
    private val statusShown: () -> Unit = { if (!waiting && !isFinishing) showStart(said) }
    private var talk: CompletableFuture<Boolean>? = null
    /** The page about connecting the first computer is open. */
    private var connecting = false
    /** What is connected is another phone that has the vault, not a computer. */
    private var fromPhone = false
    private var phoneConnect: PhoneConnect? = null
    private var dialog: AlertDialog? = null
    private val copies by lazy { CopySaver(this) { showStart("") } }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        Talks.app = applicationContext
        screen = Screen(this)
        store = Store(this)
        Choices.load(this)
        setContentView(screen.view)
        if (store.isPaired) ListenService.start(this)
    }

    override fun onStart() {
        super.onStart()
        Talks.onScreen++
        Vault.cameBack()
        Talks.vaultArrived = arrived
        if (!waiting) showStart("")
        Talks.statusChanged = statusShown
    }

    override fun onStop() {
        Talks.onScreen--
        if (Talks.vaultArrived === arrived) Talks.vaultArrived = null
        // the page that comes to the front has set its own by now
        if (Talks.statusChanged === statusShown) Talks.statusChanged = null
        Vault.left()
        super.onStop()
    }

    override fun onDestroy() {
        stopPairing()
        dialog?.dismiss()
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (!waiting && !connecting) return super.onBackPressed()
        connecting = connecting && waiting
        showStart("")
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        if (code == VISIBLE) {
            if (result == RESULT_CANCELED && waiting) showStart("The other phone cannot find this one unless it is visible. Try again and allow it.")
            return
        }
        if (!copies.answered(code, result, data) && code == OPEN_COPY) data?.data?.takeIf { result == RESULT_OK }?.let(::bringCopy)
    }

    private fun ask(question: AlertDialog.Builder) {
        dialog?.dismiss()
        dialog = question.show()
    }

    /** The words over the settings now. */
    private var said = ""

    private fun showStart(problem: String) {
        said = problem
        stopPairing()
        screen.clear()
        val computers = store.computers
        if (!connecting && (computers.isNotEmpty() || Vault.exists(this))) {
            showSettings(problem, computers)
            if (dialog?.isShowing != true) AskAlerts.question(this, store)?.let(::ask)
            // with only the unlocking, this is the screen the app opens on
            WhatsNew.showOnce(this)
            return
        }
        setContentView(screen.view)
        if (connecting) showConnecting(problem) else showWelcome(problem)
    }

    private fun showWelcome(problem: String) {
        screen.title("Agneta")
        if (problem != "") screen.text(problem)
        screen.text("Agneta keeps your passwords in one locked file, the vault. This phone has none yet. How do you want to start?")
        screen.button("Make a new vault...") { MasterActivity.start(this, MasterActivity.Task.Make) }
        screen.button("Get my vault from a computer...") { connecting = true; fromPhone = false; showStart("") }
        screen.button("Get my vault from another phone...") { connecting = true; fromPhone = true; showStart("") }
        screen.button("Restore my vault from a saved copy...") { chooseCopy() }
        screen.text("The phone does not need a computer. One can be connected later, and then both have the same passwords and the phone unlocks the computer too.")
    }

    private fun chooseCopy() {
        val open = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
        runCatching { startActivityForResult(open, OPEN_COPY) }.onFailure { showStart("This phone has no app to choose a file with.") }
    }

    private fun bringCopy(where: Uri) {
        waiting = true
        screen.clear()
        screen.title("Restoring your vault")
        thread(name = "bring") {
            val problem = runCatching {
                val data = (contentResolver.openInputStream(where) ?: throw VaultException("The file cannot be read.")).use { it.readNBytes(MOST_BYTES + 1) }
                if (data.size > MOST_BYTES) throw VaultException("The file is too big for a vault.")
                if (data.size < 64 || String(data, 0, 6, Charsets.ISO_8859_1) != "AGNETA") throw VaultException("This file is no copy of a vault.")
                Vault.bring(this, data)
            }.exceptionOrNull()
            runOnUiThread {
                waiting = false
                if (isDestroyed) return@runOnUiThread
                if (problem != null) return@runOnUiThread showStart("The vault was not restored. ${problem.message ?: ""}".trim())
                Toast.makeText(this, "Your passwords are here. Type the master password to open them.", Toast.LENGTH_LONG).show()
                openVault()
            }
        }
    }

    private fun showConnecting(problem: String) {
        screen.title(if (fromPhone) "Connect a phone" else "Connect a computer")
        if (fromPhone) screen.text("Another phone with Agneta sends your passwords to this one, and the two stay the same from then on. This phone opens them with your fingerprint or face.")
        else if (Vault.exists(this)) screen.text("A computer with Agneta gets the passwords of this phone, and both stay the same from then on. If it has a vault of its own already, the two are not merged: take one that has none yet.")
        else screen.text("It sends your passwords to this phone, and the phone unlocks it with your fingerprint or face. The phone can also do that alone, without the passwords.")
        val fingers = getSystemService(BiometricManager::class.java).canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        if (fingers == BiometricManager.BIOMETRIC_ERROR_NO_HARDWARE || fingers == BiometricManager.BIOMETRIC_ERROR_HW_UNAVAILABLE) {
            screen.text(if (fromPhone) "This phone has no fingerprint reader or face unlock that Android rates as strong, so it cannot be connected with another phone. Restore your vault from a saved copy instead."
                else "This phone has no fingerprint reader or face unlock that Android rates as strong, so it cannot be connected with a computer. It can still type logins on a computer as a keyboard.")
            screen.button("Back") { onBackPressed() }
            return
        }
        if (fingers != BiometricManager.BIOMETRIC_SUCCESS) {
            screen.step("First, a fingerprint or face")
            screen.text("The phone opens your computers only with the secure biometrics Android supports, a fingerprint or a face unlock it rates as strong, never with the PIN or pattern of the screen lock: those are easy to watch over a shoulder.")
            screen.text("Add a fingerprint, or a face if the phone offers it, in the phone's settings. Android may ask for a screen lock first. Come back here afterwards, and Agneta goes on.")
            screen.button("Add a fingerprint or face") { MasterActivity.enrollFinger(this) }
            screen.button("Back") { onBackPressed() }
            return
        }
        screen.text(if (fromPhone) "The phones find each other over Bluetooth. They are not paired in Android's settings, so neither gets anything of the other but Agneta's vault. This phone asks to be visible for two minutes; allow that."
            else "The phone and the computer have to know each other over Bluetooth, the way a headset does. If they do not yet, connect them in the Bluetooth settings first.")
        if (problem != "") screen.text(problem)
        if (!fromPhone) screen.button("Bluetooth settings") { startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS)) }
        screen.button(if (fromPhone) "Wait for the other phone..." else "Connect a computer...") { askPermissions() }
        screen.button("Back") { onBackPressed() }
    }

    /** Once there is a vault or a computer: what the phone keeps and how it opens, what is connected, the app, and last what removes the passwords. */
    private fun showSettings(problem: String, computers: List<Store.Computer>) {
        fileHere = Vault.exists(this)
        val page = SettingsPage(this, "Settings", if (isTaskRoot) null else ({ finish() }))
        setContentView(page.view)
        if (problem != "") page.notice(problem)
        showOffer(page)
        Update.version(this)?.let {
            page.section("Update")
            page.row("Install version $it", "Your computer sent a newer Agneta for this phone", SettingsPage.Look.Action) {
                startActivity(Intent(this, UpdateActivity::class.java))
            }
        }
        showVaultPart(page)
        val real = computers.filter { !it.isPhone }
        page.section("Computers")
        showComputers(page, real)
        if (real.isNotEmpty()) AskAlerts.missing(this)?.let { missing ->
            page.row(missing.title, missing.row, SettingsPage.Look.Action, R.drawable.ic_phone_off) { AskAlerts.openSettings(this, missing) }
        }
        page.row("Connect a computer", if (real.isEmpty()) "It gets your passwords from this phone, and the phone unlocks it" else "Another one, or a new one that gets your passwords from this phone",
            SettingsPage.Look.Action, R.drawable.ui_add) {
            fromPhone = false
            // the first one comes with the page about Bluetooth and the fingerprint
            if (real.isEmpty()) { connecting = true; showStart("") } else askPermissions()
        }
        if (fileHere) page.row("Type on a computer as a keyboard", "For a computer without Agneta", icon = R.drawable.ic_keyboard) { openList(MainActivity.GO_KEYBOARD) }
        if (real.isNotEmpty()) page.footnote("When Agneta is locked on one of them, this phone opens it with your fingerprint or face.")
        showPhones(page, computers.filter { it.isPhone })
        if (fileHere && Vault.isWanted(this)) {
            page.section("Other people")
            val people = People(this).all.size
            // the groups are known only while the vault is open
            val groups = if (Vault.entries == null) 0 else Vault.groups.size
            val counts = listOfNotNull(if (people == 1) "1 person" else if (people > 1) "$people people" else null, if (groups == 1) "1 group" else if (groups > 1) "$groups groups" else null)
            page.row("Sharing", if (counts.isEmpty()) "Share a few entries with somebody else's phone" else counts.joinToString(", "), icon = R.drawable.ic_person) {
                if (Vault.entries != null) startActivity(Intent(this, PeopleActivity::class.java)) else openList(MainActivity.GO_SHARING)
            }
        }
        page.section("App")
        if (BuildConfig.PLAY) page.row("Version ${BuildConfig.VERSION_NAME}", "Google Play keeps it up to date. The app never uses the Internet.", icon = R.drawable.ic_update)
        else page.row("Check for updates", "Version ${BuildConfig.VERSION_NAME}. ${if (real.isEmpty()) "The app never uses the Internet." else "Asks your computer, as the phone never uses the Internet."}", icon = R.drawable.ic_update) {
            startActivity(Intent(this, UpdateActivity::class.java))
        }
        page.row("Share Agneta", "Give the app to somebody else", icon = R.drawable.ic_qr) { startActivity(Intent(this, ShareActivity::class.java)) }
        page.row("This phone's name", "${store.ownName}. Computers and phones you connect from now on show it", icon = R.drawable.ic_phone_on) { askOwnName() }
        showRemoval(page)
    }

    /** The list, which opens what was asked for once the vault is open. */
    private fun openList(go: String) {
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP).putExtra(MainActivity.GO, go))
        finish()
    }

    /** Another vault came from a computer or a phone. Both are kept until this is answered. */
    private fun showOffer(page: SettingsPage) {
        val other = Vault.offeredBy(this) ?: return
        val name = other.name
        val isComputer = !other.isPhone && other.address == ""
        page.section("$name has a different vault")
        page.row("Keep the vault of this phone", "The one of $name is not asked about again", icon = R.drawable.ui_login) {
            thread(name = "decline") {
                Vault.declineOffer(this)
                runOnUiThread {
                    if (!isDestroyed) showStart("The phone keeps its own vault." +
                        if (isComputer) " To use it on $name too, start there without a vault and choose \"Get my vault from my phone...\"." else "")
                }
            }
        }
        page.row("Take the vault of $name...", "It takes the place of the one on this phone", SettingsPage.Look.Danger, if (isComputer) R.drawable.ic_computer else R.drawable.ic_phone_on) {
            ask(AlertDialog.Builder(this).setTitle("Replace the vault on this phone?")
                .setMessage("The passwords that are only on this phone are gone then. Save a copy of its vault first, unless you are sure that you do not need it.")
                .setPositiveButton("Replace it") { _, _ ->
                    thread(name = "take") {
                        val problem = runCatching { Vault.takeOffer(this) }.exceptionOrNull()
                        runOnUiThread {
                            if (problem == null) Vault.lock()
                            if (!isDestroyed) showStart(if (problem == null) "The phone has the vault of $name now." else "Nothing was replaced. ${problem.message ?: ""}".trim())
                        }
                    }
                }
                .setNeutralButton("Save a copy first") { _, _ -> copies.choosePlace() }
                .setNegativeButton("Cancel", null))
        }
        page.footnote("What $name sent is not a copy of the vault on this phone, or its master password was changed there. Two vaults are not merged, so nothing was replaced.")
    }

    private fun showVaultPart(page: SettingsPage) {
        page.section("Passwords on this phone")
        if (!Vault.isWanted(this)) {
            page.row("Keep my passwords on this phone", "The computer sends a locked copy. It opens with your fingerprint or face, or the master password.", SettingsPage.Look.Action, R.drawable.ic_key) {
                Vault.setWanted(this, true)
                // the computers that are near send their copy right away
                Talks.tellAll("changed")
                showStart("")
            }
            page.footnote("Off: this phone only unlocks your computers.")
            return
        }
        if (!fileHere) {
            // a phone brings them when no computer is connected
            val phone = store.computers.firstOrNull { it.isPhone }?.takeIf { store.computers.all { other -> other.isPhone } }
            page.row(if (Talks.doing != "" && Talks.doingWith != "") "Coming over now" else "Not here yet",
                if (phone != null) "They come from ${phone.name} in a moment. Keep the two phones near each other."
                else "They come over Bluetooth when you unlock Agneta on the computer, or with \"Sync now\" under Phone in its menu.", icon = R.drawable.ic_key, dot = false)
            return
        }
        val isAlone = store.others.isEmpty()
        val day = DateUtils.getRelativeTimeSpanString(Vault.receivedAt(this), System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS)
        // alone or changed here, the file has the time of the last change made here
        page.row("Show my passwords", when {
            isAlone -> "Only on this phone. Last changed $day"
            !Vault.isChanged(this) -> "Last came over $day"
            store.computers.any { !it.isPhone } -> "Changed here. The computer fetches it when it is unlocked, or with \"Sync now\" under Phone in its menu."
            else -> "Changed here. The other phone gets it with the next sync."
        }, icon = R.drawable.ui_login) { openVault() }
        page.row("Save a copy of the vault", if (Vault.isSaved(this)) "A copy was saved since the last change" else "No copy was saved since the last change", icon = R.drawable.ui_copy) { ask(copies.question()) }

        page.section("Unlocking")
        val fingerOn = store.opensHere(Vault.sealed(this)) != null
        if (fingerOn || MasterActivity.canUseFinger(this))
            page.row("Fingerprint or face", if (fingerOn) "On" else "Off. Only the master password opens them now", icon = R.drawable.ic_key) { if (fingerOn) askFingerOff() else turnFingerOn() }
        page.row("Change the master password", icon = R.drawable.ic_key) { MasterActivity.start(this, MasterActivity.Task.Change) }
        val words = Vault.wordsMade(this)
        page.row("Recovery words", if (words != null) "Made on ${MasterActivity.dayOf(words)}" else "None. They open the vault if you forget the master password", icon = R.drawable.ui_note) {
            MasterActivity.start(this, MasterActivity.Task.Words)
        }
        val lock = Choices.lockMinutes(this)
        page.row("Lock after", "${Choices.minutes(lock)} in the background", icon = R.drawable.ui_lock) { anchor ->
            choose(anchor, Choices.LOCK_MINUTES, lock, Choices::minutes) { Choices.setLockMinutes(this, it) }
        }
        val clip = Choices.clipSeconds(this)
        page.row("Clear copied passwords after", Choices.seconds(clip), icon = R.drawable.ui_copy) { anchor ->
            choose(anchor, Choices.CLIP_SECONDS, clip, Choices::seconds) { Choices.setClipSeconds(this, it) }
        }

        val canFill = FillSetupActivity.isPossible(this)
        if (!canFill && !Passkeys.isPossible()) return
        page.section("Filling in")
        if (canFill) page.row("Fill in logins", if (FillSetupActivity.isOn(this)) "On, in apps and the browser" else "Off. Tap to let Agneta fill in apps and the browser", icon = R.drawable.ic_key) {
            startActivity(Intent(this, FillSetupActivity::class.java))
        }
        if (Passkeys.isPossible()) page.row("Passkeys", if (Passkeys.isOn(this)) "On. Sites that offer passkeys can keep them in Agneta" else "Off. Tap, then pick Agneta to keep the passkeys of sites", icon = R.drawable.ic_key) {
            Passkeys.openSettings(this)
        }
    }

    private fun askFingerOff() = ask(AlertDialog.Builder(this).setTitle("Turn off your fingerprint or face?")
        .setMessage("Only the master password opens the passwords on this phone then." +
            if (store.computers.any { !it.isPhone && it.hasKey }) " The phone still unlocks your computers with your fingerprint or face." else "")
        .setPositiveButton("Turn it off") { _, _ ->
            store.forgetOwn()
            store.fingerOff = true
            showStart("Your fingerprint or face no longer opens the passwords on this phone.")
        }
        .setNegativeButton("Cancel", null))

    private fun turnFingerOn() {
        store.fingerOff = false
        // a key that a computer or phone gave still opens them; else one is made, with the master password
        if (store.opens(Vault.sealed(this)) != null) showStart("Your fingerprint or face opens the passwords on this phone again.")
        else MasterActivity.start(this, MasterActivity.Task.Finger)
    }

    private fun askOwnName() {
        val edit = EditText(this).apply { setText(store.ownName); setSingleLine(); selectAll() }
        ask(AlertDialog.Builder(this).setTitle("This phone's name").setView(edit)
            .setMessage("Computers and phones show it when you connect them. The ones that are connected already keep the name they have. Leave it empty for the model, ${android.os.Build.MODEL}.")
            .setPositiveButton("OK") { _, _ -> store.ownName = edit.text.toString(); showStart("") }
            .setNegativeButton("Cancel", null))
    }

    /** Last on the page, on a card of its own: what takes the passwords off this phone. */
    private fun showRemoval(page: SettingsPage) {
        if (!Vault.isWanted(this)) return
        page.section("")
        if (Vault.isOnlyHere(this)) {
            page.row("Delete the vault", "No other device has it", SettingsPage.Look.Danger, R.drawable.ui_delete) { askToDeleteAll() }
            return
        }
        val others = store.others
        val where = if (others.size == 1) others[0].name else "your other devices"
        val unlocked = store.computers.filter { !it.isPhone }
        page.row(if (fileHere) "Remove the passwords from this phone" else "Do not keep my passwords here", "They stay on $where", SettingsPage.Look.Danger, R.drawable.ui_delete) {
            ask(AlertDialog.Builder(this).setTitle(if (fileHere) "Remove the passwords?" else "Do not keep them here?")
                .setMessage("They stay on $where" + (if (unlocked.isEmpty()) "." else ", and this phone still unlocks ${if (unlocked.size > 1) "your computers" else if (others.size == 1) "it" else unlocked[0].name}.") + lostChanges + lostShared)
                .setPositiveButton(if (fileHere) "Remove" else "Do not keep them") { _, _ -> Vault.remove(this); showStart("") }
                .setNegativeButton("Cancel", null))
        }
    }

    /** It may be all there is, so a tap too much does not do it. */
    private fun askToDeleteAll() = ask(AlertDialog.Builder(this).setTitle("Delete the only vault?")
        .setMessage("No other device has these passwords. Without a saved copy they are gone for good, and nobody can bring them back." +
            if (Vault.isSaved(this)) "\n\nA copy of it as it is now was saved." else "")
        .setPositiveButton("Save a copy first") { _, _ -> copies.choosePlace() }
        .setNeutralButton("Delete it...") { _, _ ->
            val typed = EditText(this).apply { hint = "DELETE"; setSingleLine() }
            ask(AlertDialog.Builder(this).setTitle("Type DELETE to delete everything").setView(typed)
                .setPositiveButton("Delete the vault") { _, _ ->
                    if (typed.text.toString().trim().equals("DELETE", ignoreCase = true)) {
                        Vault.remove(this)
                        showStart("The vault was deleted.")
                    } else showStart("The word was not typed, so nothing was deleted.")
                }
                .setNegativeButton("Cancel", null))
        }
        .setNegativeButton("Cancel", null))

    /** One of a few values, from a menu at the row. */
    private fun choose(anchor: View, values: List<Int>, now: Int, text: (Int) -> String, chosen: (Int) -> Unit) = PopupMenu(this, anchor).run {
        for (value in values) menu.add(text(value)).apply {
            isCheckable = true
            isChecked = value == now
            setOnMenuItemClickListener { chosen(value); showStart(""); true }
        }
        show()
    }

    /** What goes over the air with this one right now, in the words for its row, or null. */
    private fun doingWith(device: Store.Computer): String? =
        if (Talks.doingWith != device.mark || Talks.doing == "") null else if (Talks.doing.startsWith("Syncing")) "Syncing now" else Talks.doing

    private fun showComputers(page: SettingsPage, computers: List<Store.Computer>) {
        val now = System.currentTimeMillis()
        for (computer in computers) {
            val twin = computers.count { it.name.equals(computer.name, ignoreCase = true) } > 1
            val connected = Talks.connected.containsKey(computer.mark)
            val doing = doingWith(computer)
            val parts = mutableListOf<String>()
            parts += if (connected) "Connected now"
            else if (computer.seen == 0L) "Not heard from yet"
            else "Last here " + DateUtils.getRelativeTimeSpanString(computer.seen, now, DateUtils.MINUTE_IN_MILLIS)
            if (doing != null) parts += doing.replaceFirstChar { it.lowercase() }
            else if (Vault.isWanted(this) && Vault.exists(this))
                parts += if (Vault.isLeftLying(this, computer)) "it received your passwords but did not use them. It may have a vault of its own; two different vaults are never merged. Look at Agneta there"
                    else if (Vault.isNewsFor(this, computer)) "your latest changes are not there yet" else "up to date"
            // after the fingerprints changed
            if (!computer.hasKey) parts += "this phone does not unlock it until you connect the phone again from Phone in its menu"
            val menu: (View) -> Unit = { anchor ->
                PopupMenu(this, anchor).run {
                    menu.add("Rename...").setOnMenuItemClickListener { askName(computer); true }
                    menu.add("Forget...").setOnMenuItemClickListener { confirmForget(computer); true }
                    show()
                }
            }
            page.row(computer.name + if (twin) " (${computer.tag})" else "", parts.joinToString(", "), icon = R.drawable.ic_computer, dot = connected, more = menu, click = menu)
        }
    }

    /**
     * For somebody with more than one phone: the ones this phone connected and
     * the ones that connected it, in the same words, as they are the same to
     * the person. Then the two halves of connecting one more.
     */
    private fun showPhones(page: SettingsPage, callers: List<Store.Computer>) {
        val called = store.phones
        val all = called + callers
        val hasVault = Vault.isWanted(this) && Vault.exists(this)
        page.section("My other phones")
        val now = System.currentTimeMillis()
        for (phone in all) {
            val isCalled = called.any { it.mark == phone.mark }
            val twin = all.count { it.name.equals(phone.name, ignoreCase = true) } > 1
            val note = PhoneSync.notes[phone.mark] ?: ""
            val synced = PhoneSync.syncedAt[phone.mark]
            val behind = Vault.isNewsFor(this, phone)
            val doing = doingWith(phone)
            val menu: (View) -> Unit = { anchor ->
                PopupMenu(this, anchor).run {
                    if (isCalled || phone.address != "") menu.add("Sync now").setOnMenuItemClickListener { PhoneSync.kick(this@SetupActivity, true); true }
                    menu.add("Rename...").setOnMenuItemClickListener { askName(phone); true }
                    menu.add("Forget...").setOnMenuItemClickListener { if (isCalled) confirmForgetPhone(phone) else confirmForget(phone); true }
                    show()
                }
            }
            page.row(phone.name + if (twin) " (${phone.tag})" else "", when {
                doing != null -> doing
                note != "" -> note
                !hasVault -> "Not synced yet"
                behind -> "Your latest changes are not there yet"
                synced != null -> "Has the same passwords, synced " + DateUtils.getRelativeTimeSpanString(synced, now, DateUtils.MINUTE_IN_MILLIS)
                else -> "Has the same passwords"
            }, icon = R.drawable.ic_phone_on, dot = doing == null && note == "" && hasVault && !behind, more = menu, click = menu)
        }
        if (hasVault) page.row("Connect another phone", "This phone gives it all your passwords. On the other one tap \"Wait for my other phone\", or on a new one \"Get my vault from another phone...\"",
            SettingsPage.Look.Action, R.drawable.ui_add) { connectPhone() }
        page.row("Wait for my other phone", "This phone waits. On the phone that has your passwords, tap \"Connect another phone\"", SettingsPage.Look.Action, R.drawable.ui_add) {
            fromPhone = true
            askPermissions()
        }
        page.footnote("For somebody with more than one phone. They sync over Bluetooth when Agneta is opened on one of them and the other is near. A connected phone has everything in the vault, the trash too, so connect only phones of your own. For somebody else's phone use \"Sharing\".")
    }

    private fun connectPhone() {
        val missing = listOf(Manifest.permission.BLUETOOTH_CONNECT, Manifest.permission.BLUETOOTH_SCAN).filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isNotEmpty()) {
            // asked once; a no ends it with words
            if (askedForPhone) return showStart("Without the permission for nearby devices the phones cannot find each other. $ALLOW_IT")
            askedForPhone = true
            wantsPhone = true
            return requestPermissions(missing.toTypedArray(), 1)
        }
        askedForPhone = false
        stopPairing()
        waiting = true
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        screen.clear()
        setContentView(screen.view)
        phoneConnect = PhoneConnect(this, screen, store) { words -> phoneConnect = null; showStart(words) }.also { it.start() }
    }

    private fun confirmForgetPhone(phone: Store.Computer) = ask(AlertDialog.Builder(this).setTitle("Forget ${phone.name}?")
        .setMessage("This phone no longer brings it your changes. It keeps the passwords it has, and still opens them.")
        .setPositiveButton("Forget") { _, _ ->
            store.forget(phone)
            Vault.forgetCame(this, phone)
            if (!store.isPaired) ListenService.stop(this)
            PhoneSync.notes.remove(phone.mark)
            showStart("")
        }
        .setNegativeButton("Cancel", null))

    /** The name is the one this phone uses for it; "this phone" is the one in the hand everywhere else. */
    private fun askName(computer: Store.Computer) {
        val edit = EditText(this).apply { setText(computer.name); setSingleLine(); selectAll() }
        ask(AlertDialog.Builder(this).setTitle("Name for ${computer.name}").setView(edit)
            .setMessage("Only this phone uses it.")
            .setPositiveButton("Rename") { _, _ -> store.rename(computer, edit.text.toString()); showStart("") }
            .setNegativeButton("Cancel", null))
    }

    /** For the questions before the passwords are removed. */
    private val lostShared get() = if (!Vault.hasShared(this)) "" else
        "\n\nShared groups are different: their entries are only on this phone and on the phones of the people in the group. " +
            "They are deleted here, and the people you connected are forgotten."

    private val lostChanges get() = if (Vault.isChanged(this)) "\n\nThe changes you made on this phone have not gone anywhere else yet. They will be lost." else ""

    private fun openVault() {
        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP))
        finish()
    }

    private fun confirmForget(computer: Store.Computer) {
        val isLast = store.computers.size == 1
        val hasVault = Vault.exists(this)
        // the finger may open the vault here with the key of this computer
        val losesFinger = store.opensHere(Vault.sealed(this))?.mark == computer.mark
        ask(AlertDialog.Builder(this).setTitle("Forget ${computer.name}?")
            .setMessage((if (computer.isPhone) "The two phones no longer sync. Each keeps the passwords it has, and the master password still opens them."
                else "The phone no longer unlocks it, and no longer brings it your changes. " +
                    (if (!hasVault) "" else if (isLast) "The passwords stay on this phone. " else "The passwords stay on this phone and your other computers. ") +
                    "The computer keeps its own, and the master password still opens them.") +
                if (losesFinger && isLast) "\n\nOn this phone your fingerprint or face can be turned on again in these settings afterwards, with the master password." else "")
            .setPositiveButton("Forget") { _, _ ->
                store.forget(computer)
                if (isLast && !hasVault) Vault.remove(this)
                // a phone that was connected from here still calls
                if (!store.isPaired) ListenService.stop(this)
                showStart("")
            }
            .setNegativeButton("Cancel", null))
    }

    private fun askPermissions() {
        val missing = buildList {
            add(Manifest.permission.BLUETOOTH_CONNECT)
            if (android.os.Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
        }.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isEmpty()) waitForComputer() else requestPermissions(missing.toTypedArray(), 1)
    }

    /** The permission was asked for to call another phone. */
    private var wantsPhone = false
    private var askedForPhone = false

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) {
        if (permissions.isEmpty()) return
        val forPhone = wantsPhone
        wantsPhone = false
        if (forPhone) connectPhone()
        else if (checkSelfPermission(Manifest.permission.BLUETOOTH_CONNECT) != PackageManager.PERMISSION_GRANTED)
            showStart((if (fromPhone) "Without the permission for nearby devices the phones cannot reach each other." else "Without the permission for nearby devices the computer cannot reach the phone.") + " $ALLOW_IT")
        else waitForComputer()
    }

    /** For a phone that waits for another: nobody came while it could be found. */
    private val tooLate = Runnable { if (waiting && Talks.pairingScreen != null) showStart("Nobody connected in time. Try again.") }

    private fun waitForComputer() {
        val bluetooth = getSystemService(BluetoothManager::class.java)?.adapter
        if (!BuildConfig.DEBUG && bluetooth?.isEnabled != true) {
            showStart("Bluetooth is off. Turn it on first.")
            return
        }
        ListenService.start(this)
        // the other phone finds this one by looking, as the two are not paired in Android
        if (fromPhone && bluetooth?.isEnabled == true)
            runCatching { startActivityForResult(Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE).putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, VISIBLE_SECONDS), VISIBLE) }
        waiting = true
        connecting = false
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        screen.clear()
        setContentView(screen.view)
        screen.title(if (fromPhone) "Waiting for the other phone" else "Waiting for the computer")
        screen.text(if (fromPhone) "On the phone that has your passwords, open Agneta's settings and choose \"Connect another phone\". Keep the two phones close to each other."
            else "In Agneta on the computer choose Phone in the menu and click \"Connect a phone...\". On a new one, choose \"Get my vault from my phone...\".")
        if (fromPhone) screen.text("This phone can be found for two minutes.")
        screen.button("Cancel") { showStart("") }
        Talks.pairingDisturbed = { if (waiting) showStart("The connection broke off too often, so nothing was connected. Try again, somewhere else if you can.") }
        Talks.pairingScreen = { pairing -> Steps(pairing) }
        // a computer is paired in Android and finds the phone at any time; a phone only while this one is visible
        Talks.main.removeCallbacks(tooLate)
        if (fromPhone) Talks.main.postDelayed(tooLate, VISIBLE_SECONDS * 1000L)
    }

    private fun stopPairing() {
        waiting = false
        Talks.main.removeCallbacks(tooLate)
        phoneConnect?.stop()
        phoneConnect = null
        Talks.pairingScreen = null
        Talks.pairingDisturbed = null
        talk?.complete(false)
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        if (!store.isPaired) ListenService.stop(this)
    }

    /** Called from the connection's thread, which waits for the answers. */
    private inner class Steps(private val pairing: Pairing) : PairingAnswer {
        private val stop = CancellationSignal()

        private fun ask(show: (CompletableFuture<Boolean>) -> Unit): Boolean {
            val answer = CompletableFuture<Boolean>()
            runOnUiThread {
                if (waiting) {
                    talk = answer
                    show(answer)
                } else answer.complete(false)
            }
            return answer.get()
        }

        override fun numbersMatch(): Boolean = ask { answer ->
            Talks.pairingScreen = null  // one at a time
            screen.clear()
            screen.title("Does ${pairing.computer} show this number?")
            screen.number(pairing.number.chunked(3).joinToString(" "))
            screen.button("Yes, it is the same") {
                // the number stays: the other side still asks about it
                screen.answered("Now confirm it on ${pairing.computer}. Then this phone asks for your fingerprint or face.") { showStart("") }
                answer.complete(true)
            }
            screen.button("No, it differs") { answer.complete(false) }
            screen.button("Cancel") { showStart("") }
        }

        /** What the computer gave, for letting it open the passwords afterwards. */
        private var given: Pair<ByteArray, ByteArray>? = null

        /** The question comes first, so nothing stands between the finger and the answer to the computer. */
        override fun store(id: ByteArray, secret: ByteArray): Boolean {
            // another phone is connected for the passwords, and for nothing else
            if (!Vault.isWanted(this@SetupActivity)) Vault.setWanted(this@SetupActivity, fromPhone || ask(::askForVault))
            return ask { answer ->
                val (alias, fresh) = store.cipherToStore()
                askFinger(this@SetupActivity, if (fromPhone) "Open your passwords on this phone" else "Unlock ${pairing.computer} with this phone", "",
                    "The key is kept in the phone and needs your fingerprint or face every time.", fresh, stop) { cipher, _ ->
                    if (cipher != null) {
                        store.save(pairing.computer, id, pairing.channelKey, secret, alias, cipher)
                        if (fromPhone) {
                            store.markPhone(id, pairing.from)
                            // the same phone connected once more gets one row, not two
                            for (old in store.dropEarlier(id)) Vault.forgetCame(this@SetupActivity, old)
                        }
                        given = id.copyOf() to secret.copyOf()
                    }
                    secret.fill(0)
                    answer.complete(cipher != null)
                }
            }
        }

        private fun askForVault(answer: CompletableFuture<Boolean>) {
            AlertDialog.Builder(this@SetupActivity).setTitle("Keep your passwords on this phone too?")
                .setMessage("The computer sends a locked copy whenever something changed. It opens with your fingerprint or face, or with the master password.")
                .setPositiveButton("Keep them here") { _, _ -> answer.complete(true) }
                .setNegativeButton("Only unlock the computer") { _, _ -> answer.complete(false) }
                .setCancelable(false).show()
        }

        override fun finished(problem: String?) = runOnUiThread {
            stop.cancel()
            if (!waiting) return@runOnUiThread
            val wasPhone = fromPhone
            // a phone that calls has the vault itself, and made its way in there
            val asksIn = !wasPhone && problem == null && Vault.isWanted(this@SetupActivity) && Vault.exists(this@SetupActivity) &&
                given?.let { !store.isIn(Vault.sealed(this@SetupActivity), it.first) } == true
            // with the question about its way in next, there is nothing to try yet
            showStart(problem ?: if (wasPhone) COMING else if (asksIn) "Done. ${pairing.computer} is connected." else "Done. Try it: lock Agneta and unlock it with the phone.")
            val (id, secret) = given ?: return@runOnUiThread
            given = null
            if (asksIn) letIn(pairing.computer, id, secret) else secret.fill(0)
        }
    }

    /**
     * A computer that has no way in yet gets one from the phone, so it opens
     * without the master password. Taken from what already opens the file:
     * the passwords open here, or another computer's key with a fingerprint or face.
     */
    private fun letIn(name: String, id: ByteArray, secret: ByteArray) {
        AlertDialog.Builder(this).setTitle("Let $name open your passwords?")
            .setMessage("It opens them with this phone from then on, without the master password. Allow this only for a computer of your own.\n\n" +
                "If it has a vault of its own already, nothing is merged or replaced, there or here.")
            .setPositiveButton("Allow") { _, _ -> withKey(name) { key -> addTo(name, key, id, secret) } }
            .setNegativeButton("Not now") { _, _ -> secret.fill(0) }
            .setCancelable(false).show()
    }

    private fun withKey(name: String, use: (ByteArray) -> Unit) {
        Vault.keyNow()?.let { use(it); return }
        val data = Vault.sealed(this) ?: return
        val other = store.opens(data) ?: return showStart("Only the master password opens the passwords on this phone. Type it on $name.")
        val cipher = try {
            other.cipherToRead()
        } catch (_: Exception) {
            return showStart("The phone's key is gone. Type the master password on $name.")
        }
        askFinger(this, "Let $name in", "", "Your fingerprint or face opens the passwords here to give $name its own key.", cipher, CancellationSignal()) { unlocked, problem ->
            if (unlocked == null) {
                if (problem != "") showStart(problem)
                return@askFinger
            }
            val got = other.secret(unlocked)
            thread(name = "let-in") {
                val key = runCatching { Vault.keyFor(data, other.id, got) }
                got.fill(0)
                runOnUiThread { key.onSuccess(use).onFailure { showStart("It did not work: ${it.message}") } }
            }
        }
    }

    private fun addTo(name: String, key: ByteArray, id: ByteArray, secret: ByteArray) {
        thread(name = "let-in") {
            val done = runCatching { Vault.addComputer(this, key, id, secret) }
            key.fill(0)
            secret.fill(0)
            runOnUiThread {
                done.onSuccess {
                    Talks.tellAll("changed")
                    showStart("$name opens your passwords now. It gets them in a moment; then lock Agneta there and unlock it with the phone.")
                }.onFailure { showStart("$name could not be let in: ${it.message}") }
            }
        }
    }

    private companion object {
        const val OPEN_COPY = 43
        const val VISIBLE = 44
        /** How long Android keeps the phone visible to others, and so how long waiting for a phone makes sense. */
        const val VISIBLE_SECONDS = 120
        const val COMING = "Done. Your passwords come over in a moment, and open with your fingerprint or face."
        // as much as a computer takes from a phone
        const val MOST_BYTES = 64 * 1024 * 1024
    }
}
