package us.tonystone.agneta

import android.app.Activity
import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Typeface
import android.hardware.biometrics.BiometricManager
import android.os.Bundle
import android.os.CancellationSignal
import android.provider.Settings
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.CheckBox
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import java.security.SecureRandom
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import kotlin.concurrent.thread

/**
 * What opens the vault: making one with its master password, a new master
 * password, the recovery words on paper, and the finger. A vault that is made
 * here is on the disk before anything else is asked.
 */
class MasterActivity : Activity() {
    enum class Task { Make, Change, Words, Recover, Finger }

    private lateinit var screen: Screen
    private lateinit var store: Store
    private val pieces by lazy { Pieces(this) }
    private var busy = false
    /** Opens the vault while this goes on. */
    private var key: ByteArray? = null
    /** The words on the screen, until the paper was checked. */
    private var entropy: ByteArray? = null
    private var finger: CancellationSignal? = null
    /** For coming back from the phone's settings. */
    private var again: (() -> Unit)? = null
    private val whenLocked: () -> Unit = {
        if (again == null) finish() else {
            // adding a fingerprint in the phone's settings takes a while
            forget()
            again = ::askForFinger
        }
    }

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        Talks.app = applicationContext
        if (!BuildConfig.DEBUG) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        window.setHideOverlayWindows(true)
        // the words are written by hand, and the screen would go off meanwhile
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        screen = Screen(this)
        screen.view.isSaveFromParentEnabled = false
        store = Store(this)
        setContentView(screen.view)
        Vault.watchScreen(this)
        Vault.onLock += whenLocked
        val task = Task.entries.getOrNull(intent.getIntExtra(TASK, -1)) ?: return finish()
        if ((task == Task.Make) == Vault.exists(this)) return finish()
        when (task) {
            Task.Make -> askNew("Make a new vault", NEW_TEXT, "Make the vault") { make(it) }
            Task.Change -> askChange()
            Task.Words -> askMaster("Recovery words", "They open the vault when the master password is forgotten. Type the master password first.") { showWordsChoice(it) }
            Task.Recover -> askForWords()
            Task.Finger -> Vault.keyNow().let { open ->
                if (open != null) offerFinger(open) else askForFinger()
            }
        }
    }

    override fun onStart() {
        super.onStart()
        Talks.onScreen++
        Vault.cameBack()
        again?.let { again = null; it() }
    }

    override fun onStop() {
        Talks.onScreen--
        Vault.left()
        super.onStop()
    }

    override fun onDestroy() {
        Vault.onLock -= whenLocked
        finger?.cancel()
        forget()
        super.onDestroy()
    }

    private fun forget() {
        // a thread that still works has the key
        if (!busy) key?.fill(0)
        key = null
        entropy?.fill(0)
        entropy = null
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (!busy) super.onBackPressed()
    }

    // the pieces

    private fun page(title: String, vararg texts: String) {
        screen.clear()
        screen.title(title)
        texts.filter { it != "" }.forEach(screen::text)
    }

    private fun field(name: String, isLast: Boolean): EditText = EditText(this).apply {
        hint = name
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
        typeface = Typeface.DEFAULT
        imeOptions = (if (isLast) EditorInfo.IME_ACTION_DONE else EditorInfo.IME_ACTION_NEXT) or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
    }

    private fun note(): TextView = pieces.label("", 15f, pieces.ink).apply {
        gravity = Gravity.CENTER
        accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        // above the keyboard, where it can be read while typing
        addTextChangedListener(object : TextWatcher {
            override fun afterTextChanged(s: Editable) { if (s.isNotEmpty() && isAttachedToWindow) post { requestRectangleOnScreen(Rect(0, 0, width, height)) } }
            override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
        })
    }

    private fun EditText.onChange(act: () -> Unit) = addTextChangedListener(object : TextWatcher {
        override fun afterTextChanged(s: Editable) = act()
        override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
        override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
    })

    private fun EditText.onEnter(act: () -> Unit) = setOnEditorActionListener { _, _, _ -> act(); true }

    /** The password twice, checked as the computer does. */
    private fun askNew(title: String, text: String, button: String, withOld: Boolean = false, done: (String) -> Unit) {
        page(title, text)
        val old = field("Current master password", false)
        if (withOld) screen.view(old)
        val first = field(if (withOld || key != null) "New master password" else "Master password", false)
        val second = field("Type it again", true)
        val meter = StrengthBar(pieces)
        val strength = note()
        val same = note()
        val problem = note().apply { setTextColor(pieces.alarm) }
        var bits = 0
        var warnedAbout = ""

        fun compare() {
            val a = first.text.toString()
            val b = second.text.toString()
            same.text = if (b == "" || b != a && a.startsWith(b)) "" else if (a == b) "The two are the same." else "The two passwords differ."
            if (a == b) same.setTextColor(pieces.ink) else same.setTextColor(pieces.alarm)
        }

        fun judge() {
            val password = first.text.toString()
            val it = Vault.strengthOf(password)
            bits = it.bits
            meter.show(if (password == "") -1 else it.score)
            strength.text = if (password == "") "Type one to see how long guessing it would take."
                else "${it.label}, ${password.codePointCount(0, password.length)} characters\nTo guess it, 1000 graphics cards need\n${it.time} with Agneta,\n${it.plainTime} with plain SHA-256."
            problem.text = ""
            compare()
        }

        fun go() {
            val password = first.text.toString()
            fun wrong(text: String, at: EditText) {
                // at the box, which the keyboard does not cover
                at.post { startTyping(at); at.error = text }
            }
            when {
                withOld && old.text.isEmpty() -> wrong("Type the current master password first.", old)
                // counted as the computer counts them
                password.toByteArray().size < LEAST -> wrong("The master password needs at least $LEAST characters.", first)
                password != second.text.toString() -> wrong("The two passwords differ.", second)
                bits < ENOUGH_BITS && warnedAbout != password -> {
                    warnedAbout = password
                    problem.text = "This password is easy to guess. Make it longer, or tap again to use it anyway."
                }
                !hasMemory() -> problem.text = NO_MEMORY
                else -> {
                    hideKeyboard()
                    if (withOld) withMaster(old.text.toString(), { old.setText(""); wrong(it, old) }) { done(password) } else done(password)
                }
            }
        }

        first.onChange(::judge)
        second.onChange { problem.text = ""; compare() }
        second.onEnter(::go)
        screen.view(first)
        screen.view(meter)
        screen.view(strength)
        screen.view(second)
        screen.view(same)
        screen.view(CheckBox(this).apply {
            this.text = "Show what I type"
            setOnCheckedChangeListener { _, on ->
                for (box in listOf(old, first, second)) {
                    val place = box.selectionStart
                    box.inputType = InputType.TYPE_CLASS_TEXT or if (on) InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS else InputType.TYPE_TEXT_VARIATION_PASSWORD
                    box.typeface = Typeface.DEFAULT
                    box.setSelection(place.coerceIn(0, box.length()))
                }
            }
        })
        screen.view(problem)
        screen.button(button) { go() }
        screen.button("Cancel") { finish() }
        judge()
    }

    /** Asks for the one of now, which opens the vault for what follows. */
    private fun askMaster(title: String, text: String, problem: String = "", done: (String) -> Unit) {
        page(title, text)
        val box = field("Master password", true)
        val says = note().apply { setTextColor(pieces.alarm) }
        says.text = problem
        fun go() {
            val password = box.text.toString()
            if (password == "") return
            hideKeyboard()
            withMaster(password, { askMaster(title, text, it, done) }) { done(password) }
        }
        box.onEnter(::go)
        screen.view(box)
        screen.view(says)
        screen.button("Next") { go() }
        screen.button("Cancel") { finish() }
        if (problem != "") box.post { startTyping(box) }
    }

    private fun withMaster(password: String, wrong: (String) -> Unit, done: () -> Unit) {
        val form = screen
        work("Making the key from your password. It is slow on purpose, against guessing.", { Vault.keyWith(this, password) }, {
            // the form comes back with what was typed into it
            screen = form
            setContentView(form.view)
            wrong(if (it is WrongKeyException) "That is not the master password." else it.message ?: "That did not work. Try again.")
        }) { key = it; done() }
    }

    /** On a thread, with the key going over the bits meanwhile. */
    private fun <T> work(doing: String, what: () -> T, failed: (Throwable) -> Unit, done: (T) -> Unit) {
        busy = true
        val used = key
        screen = Screen(this)
        screen.view.isSaveFromParentEnabled = false
        setContentView(screen.view)
        screen.title("Agneta")
        screen.view(UnlockView(pieces))
        screen.text(doing)
        thread(name = "master") {
            val result = runCatching(what)
            runOnUiThread {
                busy = false
                if (isFinishing || isDestroyed) {
                    (result.getOrNull() as? ByteArray)?.fill(0)
                    used?.fill(0)
                } else result.onSuccess(done).onFailure(failed)
            }
        }
    }

    private fun startTyping(box: EditText) {
        box.requestFocus()
        box.windowInsetsController?.show(WindowInsets.Type.ime())
    }

    private fun hideKeyboard() {
        currentFocus?.let { getSystemService(android.view.inputmethod.InputMethodManager::class.java).hideSoftInputFromWindow(it.windowToken, 0) }
    }

    /** The key takes 256 MB for a moment. Without them Android would end the app in the middle of it. */
    private fun hasMemory(): Boolean {
        val memory = ActivityManager.MemoryInfo().also { getSystemService(ActivityManager::class.java).getMemoryInfo(it) }
        return memory.availMem > NEEDED
    }

    private fun failed(title: String, problem: Throwable, retry: () -> Unit) {
        page(title, problem.message ?: "That did not work. Try again.")
        screen.button("Try again") { retry() }
        screen.button("Cancel") { finish() }
    }

    // the vault

    private fun make(password: String) {
        val round = Vault.round
        work("Making the vault. Its key is slow to make on purpose, against guessing.", { Vault.create(this, password) }, {
            failed("The vault was not made", it) { askNew("Make a new vault", NEW_TEXT, "Make the vault") { again -> make(again) } }
        }) {
            opened(it, round)
            explainWords("Your vault is made.\n\n", true)
        }
    }

    /** The vault is open from here on, unless the screen went off meanwhile. */
    private fun opened(it: Vault.Opened, round: Int) {
        key?.fill(0)
        key = it.key.copyOf()
        if (round != Vault.round) return
        Vault.readAt = Vault.receivedAt(this)
        Vault.opened(it)
    }

    private fun askChange() {
        val computers = store.computers
        askNew("Change the master password", "The vault gets a new key. Copies from before still open with the old password." +
            if (computers.isEmpty()) "" else "\n\n" + COMPUTERS_AFTER, "Change it", withOld = true) { changeTo(it, false) }
    }

    private fun changeTo(password: String, recovered: Boolean) {
        val hadWords = Vault.wordsMade(this) != null
        val round = Vault.round
        work("Making a new key from your password. It is slow on purpose, against guessing.", { Vault.changeMaster(this, key!!, password) }, {
            failed("The master password was not changed", VaultException("The vault is as it was. ${it.message ?: ""}".trim())) { changeTo(password, recovered) }
        }) {
            opened(it, round)
            Talks.tellAll("changed")
            if (hadWords) explainWords("The vault has a new master password and a new key. The old recovery words do not open it anymore, so destroy that paper.\n\n", false)
            else offerFinger(key!!)
        }
    }

    // recovery words

    private fun explainWords(before: String, isNew: Boolean) {
        page(if (isNew) "Recovery words" else "New recovery words",
            before + "Recovery words are 24 plain words that open the vault when the master password is forgotten. Agneta shows them once and does not keep them: you write them on paper.",
            "Whoever has the words and a copy of the vault gets in. So keep the paper safe, and do not write on it what the words are for. No photo of it, and do not type them anywhere else.",
            "Without recovery words, a forgotten master password means the vault cannot be opened by anyone, ever.")
        screen.button("Make recovery words") { newWords { offerFinger(key!!) } }
        screen.button("Not now") { offerFinger(key!!) }
    }

    /** With the vault opened by the master password. */
    private fun showWordsChoice(password: String) {
        val made = Vault.wordsMade(this) ?: return explainWords("", true)
        page("Recovery words", "This vault has recovery words, made on ${dayOf(made)}.",
            "Make new ones when you are not sure the paper is safe anymore. Without them, only the master password${if (store.opensHere(Vault.sealed(this)) != null) " and your fingerprint or face open" else " opens"} the vault.")
        screen.button("Make new ones") { askWhetherSeen(password, false) }
        screen.button("Remove them") { askWhetherSeen(password, true) }
        screen.button("Close") { finish() }
    }

    private fun askWhetherSeen(password: String, removing: Boolean) {
        fun goOn() = if (removing) takeWordsAway() else newWords { done("The words on your paper open the vault now. Destroy the old paper.") }
        page("Could someone have seen the old words?", "If so, the vault gets a new key as well. Otherwise the old words, with any older copy of the vault, would still lead to the key of this one.",
            if (store.computers.isEmpty()) "Your fingerprint or face has to be set up again after that." else "Your fingerprint or face has to be set up again after that. $COMPUTERS_AFTER")
        screen.button("No, nobody saw them") { goOn() }
        screen.button("Maybe, make a new key") {
            val round = Vault.round
            // the words go with the old key
            work("Making a new key. It is slow on purpose, against guessing.", { Vault.changeMaster(this, key!!, password) }, { failed("The key was not changed", it) { askWhetherSeen(password, removing) } }) {
                opened(it, round)
                Talks.tellAll("changed")
                if (removing) offerFinger(key!!) else newWords { offerFinger(key!!) }
            }
        }
        screen.button("Cancel") { finish() }
    }

    private fun takeWordsAway() = work("Saving the vault...", { Vault.setWords(this, key!!, null) }, { failed("The words were not removed", it, ::takeWordsAway) }) {
        Talks.tellAll("changed")
        done("The recovery words do not open the vault anymore.")
    }

    private fun newWords(done: () -> Unit) {
        val made = Crypto.random(32)
        entropy?.fill(0)
        entropy = made
        showWords(Vault.recoveryWords(made), done)
    }

    private fun showWords(words: List<String>, done: () -> Unit) {
        page("Write these words on paper", "In this order, by hand. Not in a file, not in a photo, not in another program. Agneta shows them only now and does not keep them.")
        screen.view(LinearLayout(this).apply {
            // down each column, as people write them
            for (half in words.withIndex().chunked(words.size / 2)) addView(LinearLayout(context).apply {
                orientation = LinearLayout.VERTICAL
                for ((i, word) in half) addView(pieces.label("${i + 1}.".padStart(3) + " $word", 17f, pieces.ink).apply {
                    typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                    setPadding(0, pieces.dp(5), 0, pieces.dp(5))
                })
            }, LinearLayout.LayoutParams(0, WRAP, 1f))
        })
        screen.button("I wrote them down") { checkPaper(words, done) }
        screen.button("Cancel") { finish() }
    }

    private fun checkPaper(words: List<String>, done: () -> Unit) {
        page("Check the paper", "Type these words from what you wrote, not from memory.")
        val asked = words.indices.shuffled(SecureRandom()).take(3).sorted()
        val boxes = asked.map { i ->
            EditText(this).apply {
                hint = "Word ${i + 1}"
                inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
                imeOptions = (if (i == asked.last()) EditorInfo.IME_ACTION_DONE else EditorInfo.IME_ACTION_NEXT) or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
                importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            }.also(screen::view)
        }
        val problem = note().apply { setTextColor(pieces.alarm) }
        screen.view(problem)
        fun check() {
            for ((box, i) in boxes.zip(asked)) if (Vault.recoveryWord(box.text.toString()) != words[i]) {
                problem.text = "Word ${i + 1} is not right. Look at the paper again, or see the words again."
                box.requestFocus()
                box.selectAll()
                return
            }
            hideKeyboard()
            keepWords(words, done)
        }
        boxes.last().onEnter(::check)
        screen.button("Check") { check() }
        screen.button("See the words again") { hideKeyboard(); showWords(words, done) }
        screen.button("Cancel") { finish() }
    }

    private fun keepWords(words: List<String>, done: () -> Unit) {
        // a lock meanwhile overwrites the ones of this screen with zeros
        val mine = key!!.copyOf()
        val made = entropy!!.copyOf()
        work("Saving the vault...", {
            try {
                Vault.setWords(this, mine, made)
            } finally {
                mine.fill(0)
                made.fill(0)
            }
        }, { failed("The words do not open the vault yet", it) { keepWords(words, done) } }) {
            entropy?.fill(0)
            entropy = null
            Talks.tellAll("changed")
            Toast.makeText(this, "The words on your paper open the vault now.", Toast.LENGTH_LONG).show()
            done()
        }
    }

    private fun askForWords(typed: String = "", problem: String = "") {
        page("Open the vault with the recovery words", "Type the 24 words from your paper, in order. The first four letters of each are enough. Then you choose a new master password.")
        val box = EditText(this).apply {
            hint = "The 24 words"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_MULTI_LINE or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD
            imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            isSingleLine = false
            minLines = 4
            gravity = Gravity.TOP
            setText(typed)
            setSelection(typed.length)
        }
        screen.view(box)
        val says = note().apply { setTextColor(pieces.alarm) }
        says.text = problem
        screen.view(says)
        screen.button("Open") {
            val text = box.text.toString()
            hideKeyboard()
            work("Opening the vault...", { Vault.keyWithRecoveryWords(this, text) }, { askForWords(text, it.message ?: "That did not work. Try again.") }) {
                key = it
                askNew("Choose a new master password", "The words are right. The vault stays locked until it has a new master password.", "Set it") { password -> changeTo(password, true) }
            }
        }
        screen.button("Cancel") { finish() }
    }

    // the finger

    private fun askForFinger() = askMaster("Your fingerprint or face", "Type the master password once more, and after that your fingerprint or face opens the vault.") { offerFinger(key!!) }

    private fun offerFinger(with: ByteArray, problem: String = "") {
        if (key !== with) key = with
        val state = getSystemService(BiometricManager::class.java).canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
        val isPossible = state == BiometricManager.BIOMETRIC_SUCCESS || state == BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED
        if (!isPossible || store.opens(Vault.sealed(this)) != null) return done("")
        page("Unlock with your fingerprint or face?", "Then the master password is needed only now and then. Type it once in a while anyway, so that you do not forget it.\n\nWhen a fingerprint or face is added or changed on this phone, Android erases the key. The master password is then needed once to turn this on again, so keep it where you can get to it.", problem)
        if (state == BiometricManager.BIOMETRIC_SUCCESS) screen.button("Use my fingerprint or face") { takeFinger() }
        else {
            screen.text("This phone has no fingerprint or face yet. Add one in its settings, and come back here. Android may ask for a screen lock first.")
            screen.button("Add a fingerprint or face") {
                again = { key?.let { offerFinger(it) } }
                enrollFinger(this)
            }
        }
        screen.button("Not now") { done("") }
    }

    private fun takeFinger() {
        val (alias, fresh) = runCatching { store.cipherToStore() }.getOrElse { return offerFinger(key!!, "Android did not make a key for it. ${it.message ?: ""}".trim()) }
        finger = CancellationSignal().also {
            askFinger(this, "Unlock Agneta", "", "The key is kept in the phone and needs your fingerprint or face every time.", fresh, it) { cipher, problem ->
                if (cipher == null) {
                    if (problem != "" && !isDestroyed) offerFinger(key!!, problem)
                    return@askFinger
                }
                val mine = key?.copyOf() ?: return@askFinger
                work("Saving the vault...", {
                    val id = store.ownId()
                    val secret = Crypto.random(Crypto.SECRET)
                    try {
                        Vault.addComputer(this, mine, id, secret)
                        store.saveOwn(id, secret, alias, cipher)
                    } finally {
                        secret.fill(0)
                        mine.fill(0)
                    }
                }, { problem -> offerFinger(key!!, "It was not set up. ${problem.message ?: ""}".trim()) }) {
                    Talks.tellAll("changed")
                    val names = store.withoutKey.joinToString(", ") { it.name }
                    done("Your fingerprint or face opens the vault now. If the fingerprints or faces on this phone change, the master password is needed once again." +
                        if (names == "") "" else "\n\nTo unlock $names with this phone again, connect the phone once more from Phone in the computer's menu.")
                }
            }
        }
    }

    private fun done(text: String) {
        if (text != "") Toast.makeText(this, text, Toast.LENGTH_LONG).show()
        // after making a vault or opening one, the passwords come next
        if (Vault.entries != null) startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP))
        finish()
    }

    companion object {
        private const val TASK = "task"
        // MinMasterLength and EnoughBits in frmnewmasterpasswordu.pas
        private const val LEAST = 8
        private const val ENOUGH_BITS = 50
        private const val NEEDED = 320L * 1024 * 1024
        private const val NO_MEMORY = "The phone does not have enough free memory for the key right now. It takes 256 MB for a moment. Close other apps and try again."
        private const val NEW_TEXT = "The master password opens everything you keep here, so make a new one, used nowhere else. Four or five words picked at random work well. " +
            "Write it on paper, and keep that at home, somewhere safe.\n\nAgneta does not keep it anywhere. Forget it, and the vault stays shut for you too."
        private const val COMPUTERS_AFTER = "Your computers ask for the new master password once, and have to be connected with this phone again."

        fun start(activity: Activity, task: Task) = activity.startActivity(Intent(activity, MasterActivity::class.java).putExtra(TASK, task.ordinal))

        fun dayOf(time: Instant): String = DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).withZone(ZoneId.systemDefault()).format(time)

        fun canUseFinger(context: Context) = context.getSystemService(BiometricManager::class.java).canAuthenticate(BiometricManager.Authenticators.BIOMETRIC_STRONG)
            .let { it == BiometricManager.BIOMETRIC_SUCCESS || it == BiometricManager.BIOMETRIC_ERROR_NONE_ENROLLED }

        /** The place in the phone's settings. */
        fun enrollFinger(activity: Activity) {
            val enroll = Intent(Settings.ACTION_BIOMETRIC_ENROLL).putExtra(Settings.EXTRA_BIOMETRIC_AUTHENTICATORS_ALLOWED, BiometricManager.Authenticators.BIOMETRIC_STRONG)
            runCatching { activity.startActivity(enroll) }.onFailure { activity.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS)) }
        }
    }
}

/** How strong a password is, in the colors the computer has for it. */
class StrengthBar(private val pieces: Pieces) : View(pieces.activity) {
    private val paint = Paint()
    private var score = -1

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    /** 0 to 100, or -1 for nothing. */
    fun show(value: Int) {
        score = value
        invalidate()
    }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) = setMeasuredDimension(MeasureSpec.getSize(widthSpec), pieces.dp(6))

    override fun onDraw(canvas: Canvas) {
        paint.color = Color.argb(60, 128, 128, 128)
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), paint)
        if (score < 0) return
        paint.color = if (score < 36) Color.rgb(208, 53, 53) else if (score < 50) Color.rgb(230, 150, 30) else Color.rgb(58, 154, 75)
        canvas.drawRect(0f, 0f, maxOf(height.toFloat(), width * score / 100f), height.toFloat(), paint)
    }
}
