package us.tonystone.agneta

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.nfc.NfcAdapter
import android.nfc.Tag
import android.nfc.tech.IsoDep
import android.provider.Settings
import android.graphics.Typeface
import android.os.Bundle
import android.os.CancellationSignal
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.text.InputType
import android.text.TextUtils
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.LinearLayout
import kotlin.concurrent.thread

/** A screen that shows what is in the vault: it asks for the finger or the password first. */
abstract class OpenActivity : Activity() {
    protected lateinit var store: Store
    protected lateinit var root: LinearLayout
    protected val pieces by lazy { Pieces(this) }
    protected val dp get() = pieces::dp
    protected var dialog: AlertDialog? = null
    private var busy = false
    private var busyText = ""
    private var finger: CancellationSignal? = null
    private var asked = false
    private val arrived: () -> Unit = ::refresh
    // a file opened with another app goes too
    private val whenLocked: () -> Unit = { CopyProvider.dropOpened(this); locked() }
    private var isStarted = false
    private var isOld = false
    /** The PIN, empty for none, while the screen waits for a security key. */
    private var keyPin: String? = null
    private val nfc: NfcAdapter? by lazy { NfcAdapter.getDefaultAdapter(this) }
    /** One that is out of sight waits until it is back. */
    private val whenOpened: () -> Unit = { if (isStarted) show() else isOld = true }

    /** Builds the screen, for a locked vault too. */
    protected abstract fun show()
    /** Vault.entries is new. */
    protected abstract fun update()
    /** There are no passwords on this phone. */
    protected abstract fun noVault()
    /** In sight again, with everything still there. */
    protected open fun cameBack() = Unit

    protected open fun locked() {
        stopKey()
        finger?.cancel()
        busy = false
        dialog?.dismiss()
        hideKeyboard()
        show()
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        Talks.app = applicationContext
        store = Store(this)
        Choices.load(this)
        // no pictures of it in the list of recent apps
        if (!BuildConfig.DEBUG) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        // nothing of it goes into the saved state either, which leaves the app
        root = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; fitsSystemWindows = true; isSaveFromParentEnabled = false }
        setContentView(root)
        Vault.onLock += whenLocked
        Vault.onOpen += whenOpened
        Vault.watchScreen(this)
        // another app could lay its own text over a question
        window.setHideOverlayWindows(true)
    }

    override fun onStart() {
        super.onStart()
        Talks.onScreen++
        isStarted = true
        // the copy of a file another app read is not needed after that
        CopyProvider.dropOpened(this)
        Vault.cameBack()
        // what another phone changed since comes in
        Talks.syncPhones()
        if (!Vault.exists(this)) return noVault()
        Talks.vaultArrived = arrived
        asked = false
        // what was there a moment ago still is, at the same place
        if (Vault.entries == null || root.childCount == 0 || isOld) show() else cameBack()
        isOld = false
        // something came while the app was out of sight
        if (Vault.entries != null && Vault.receivedAt(this) != Vault.readAt) refresh()
    }

    override fun onResume() {
        super.onResume()
        if (!isFinishing && Vault.entries == null && !asked && Talks.ask == null && store.opensHere(Vault.sealed(this)) != null) unlockWithFinger()
    }

    override fun onPause() {
        // the phone reads keys only for a screen in front
        if (keyPin != null) {
            stopKey()
            if (Vault.entries == null && !busy) showLocked("")
        }
        super.onPause()
    }

    override fun onStop() {
        Talks.onScreen--
        isStarted = false
        if (Talks.vaultArrived === arrived) Talks.vaultArrived = null  // the next screen is there first
        finger?.cancel()
        Vault.left()
        super.onStop()
    }

    override fun onDestroy() {
        dialog?.dismiss()
        Vault.onLock -= whenLocked
        Vault.onOpen -= whenOpened
        super.onDestroy()
    }

    /** Takes over what the computer sent. */
    private fun refresh() {
        val stamp = Vault.receivedAt(this)
        Vault.refresh(this) {
            Vault.readAt = stamp
            if (!isDestroyed) update()
        }
    }

    /** Dialogs do not go with the page under them, so this one is kept to close it when Agneta locks. */
    protected fun ask(question: AlertDialog.Builder) {
        dialog?.dismiss()
        dialog = question.create().also {
            if (!BuildConfig.DEBUG) it.window?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            it.show()
        }
    }

    // locked

    protected fun showLocked(problem: String, typeAgain: Boolean = false) {
        root.removeAllViews()
        val screen = Screen(this)
        root.addView(screen.view, LinearLayout.LayoutParams(MATCH, MATCH))
        screen.title("Agneta")
        if (busy) {
            screen.view(UnlockView(pieces))
            screen.text(busyText)
            return
        }
        if (keyPin != null) {
            screen.text("Hold your security key flat against the back of the phone, and keep it still until the vault opens. " +
                "Where the phone reads it differs from phone to phone; move it around slowly.")
            screen.button("Cancel") { stopKey(); showLocked("") }
            return
        }
        screen.text(if (problem != "") problem else "The vault is locked.")
        if (store.opensHere(Vault.sealed(this)) != null) screen.button("Unlock with your fingerprint or face") { unlockWithFinger() }
        val keys = if (nfc != null) Vault.securityKeys(this) else null
        if (keys != null) screen.button("Unlock with your security key") { startKey(keys.second) }
        val password = EditText(this).apply {
            hint = "Master password"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            // Android gives password boxes a typewriter font otherwise
            typeface = Typeface.DEFAULT
            imeOptions = EditorInfo.IME_ACTION_GO or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        }
        fun go() {
            val text = password.text.toString()
            if (text != "") open("That is not the master password.", "Making the key from your password. It is slow on purpose, against guessing.") { Vault.readWithPassword(it, text) }
        }
        password.setOnEditorActionListener { _, _, _ -> go(); true }
        screen.view(password)
        screen.button("Unlock") { go() }
        if (typeAgain) password.post {
            password.requestFocus()
            password.windowInsetsController?.show(WindowInsets.Type.ime())
        }
        if (Vault.wordsMade(this) != null) screen.button("Forgot it? Use the recovery words...") { MasterActivity.start(this, MasterActivity.Task.Recover) }
        screen.button("Settings") { startActivity(Intent(this, SetupActivity::class.java)) }
        // not over another app that waits for a login
        if (this is MainActivity) screen.button("Share Agneta...") { startActivity(Intent(this, ShareActivity::class.java)) }
    }

    private fun unlockWithFinger() {
        if (busy) return
        asked = true
        val opener = store.opensHere(Vault.sealed(this)) ?: return
        val cipher = try {
            opener.cipherToRead()
        } catch (_: KeyPermanentlyInvalidatedException) {
            store.loseKeys()
            val names = store.withoutKey.joinToString(", ") { it.name }
            showLocked("The fingerprints or faces on this phone changed, so Android erased the key that Agneta kept. Use the master password, and turn on your fingerprint or face again in the settings." +
                if (names == "") "" else "\n\nYour passwords still go back and forth with $names. To unlock a computer with this phone again, connect the phone once more from Phone in the computer's menu.")
            return
        }
        finger = CancellationSignal().also {
            askFinger(this, "Unlock Agneta", "", "", cipher, it) { unlocked, problem ->
                if (unlocked == null) {
                    if (Vault.entries == null && problem != "") showLocked(problem)
                } else {
                    val secret = opener.secret(unlocked)
                    open("", "Opening the vault...") { data ->
                        try {
                            Vault.readWithSecret(data, opener.id, secret)
                        } catch (e: WrongKeyException) {
                            // a copy from before the finger was set up the last time
                            if (opener is Store.Computer) throw e
                            store.forget(opener)
                            throw VaultException("Your fingerprint or face does not open this copy of the vault. Use the master password, then turn on your fingerprint or face again in the settings.")
                        } finally {
                            secret.fill(0)
                        }
                    }
                }
            }
        }
    }

    // a security key held to the phone

    private fun startKey(wantsPin: Boolean) {
        if (busy) return
        if (nfc?.isEnabled != true) {
            ask(AlertDialog.Builder(this).setTitle("NFC is off").setMessage("The phone reads the security key with NFC. Turn it on in Android's settings, then try again.")
                .setPositiveButton("Settings") { _, _ -> startActivity(Intent(Settings.ACTION_NFC_SETTINGS)) }
                .setNegativeButton("Cancel", null))
            return
        }
        if (!wantsPin) return waitForKey("")
        val box = EditText(this).apply {
            hint = "PIN of the security key"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            typeface = Typeface.DEFAULT
            imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
        }
        val frame = LinearLayout(this).apply { setPadding(dp(20), dp(8), dp(20), 0); addView(box, LinearLayout.LayoutParams(MATCH, WRAP)) }
        ask(AlertDialog.Builder(this).setTitle("Security key").setMessage("The PIN you chose for the key itself, not the master password.").setView(frame)
            .setPositiveButton("Next") { _, _ -> box.text.toString().let { if (it != "") waitForKey(it) } }
            .setNegativeButton("Cancel", null))
        box.post {
            box.requestFocus()
            box.windowInsetsController?.show(WindowInsets.Type.ime())
        }
    }

    private fun waitForKey(pin: String) {
        hideKeyboard()
        keyPin = pin
        showLocked("")
        nfc?.enableReaderMode(this, ::keyArrived, NfcAdapter.FLAG_READER_NFC_A or NfcAdapter.FLAG_READER_NFC_B or NfcAdapter.FLAG_READER_SKIP_NDEF_CHECK, null)
    }

    /** On a thread of NFC's. */
    private fun keyArrived(tag: Tag) {
        val card = IsoDep.get(tag) ?: return
        runOnUiThread {
            val pin = keyPin ?: return@runOnUiThread
            keyPin = null
            open("", "Talking to the security key. Keep it still...") { data ->
                try {
                    card.connect()
                    card.timeout = 10_000
                    Vault.readWithSecurityKey(data, pin, KeyCard(card))
                } finally {
                    runCatching { card.close() }
                    // The key is still at the phone. Let go of it now, and Android reads it itself and opens what the key says.
                    root.postDelayed({ if (keyPin == null) runCatching { nfc?.disableReaderMode(this) } }, 5000)
                }
            }
        }
    }

    private fun stopKey() {
        if (keyPin == null) return
        keyPin = null
        runCatching { nfc?.disableReaderMode(this) }
    }

    private fun open(wrong: String, doing: String, read: (ByteArray) -> Vault.Opened) {
        busy = true
        busyText = doing
        val round = Vault.round
        val stamp = Vault.receivedAt(this)
        val attempt = ++Vault.tries
        showLocked("")
        thread(name = "open") {
            val result = runCatching { read(Vault.sealed(this) ?: throw VaultException("The vault file cannot be read.")) }
            runOnUiThread {
                // locked again while it was being opened, or tried again
                if (round != Vault.round || attempt != Vault.tries) return@runOnUiThread
                busy = false
                result.onSuccess {
                    Vault.readAt = stamp
                    Vault.opened(it)
                    if (Talks.onScreen == 0) Vault.left()
                }.onFailure {
                    val mistyped = wrong != "" && it is WrongKeyException
                    showLocked(if (mistyped) wrong else it.message ?: "The passwords could not be opened.", mistyped)
                }
            }
        }
    }

    // pieces of the screens

    protected fun ripple() = obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackground)).let { a -> a.getDrawable(0).also { a.recycle() } }

    protected fun bar() = LinearLayout(this).apply {
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(56)
        setPadding(dp(4), dp(4), dp(4), 0)
    }.also { root.addView(it) }

    /** With the way back and a title. */
    protected fun bar(title: String) = bar().apply {
        addView(pieces.icon(R.drawable.ui_back, "Back") { onBackPressed() })
        addView(pieces.label(title, 20f, pieces.ink).apply { typeface = Typeface.DEFAULT_BOLD; maxLines = 6; ellipsize = TextUtils.TruncateAt.END },
            LinearLayout.LayoutParams(0, WRAP, 1f).apply { marginStart = dp(8) })
    }

    protected fun hideKeyboard() {
        currentFocus?.let { getSystemService(android.view.inputmethod.InputMethodManager::class.java).hideSoftInputFromWindow(it.windowToken, 0) }
    }
}
