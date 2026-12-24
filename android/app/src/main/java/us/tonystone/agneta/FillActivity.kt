package us.tonystone.agneta

import android.app.Activity
import android.app.AlertDialog
import android.app.NotificationManager
import android.content.Intent
import android.graphics.Typeface
import android.os.Bundle
import android.service.autofill.Dataset
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.autofill.AutofillManager
import android.view.autofill.AutofillValue
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.Toast
import org.json.JSONObject

/** Comes when the line under a box was tapped: opens the vault, finds the login and hands it over. Also keeps a login that was typed. */
class FillActivity : OpenActivity() {
    private val typed by lazy { if (intent.getBooleanExtra("save", false)) Filling.typed else null }
    private val wanted by lazy { typed?.wanted ?: Wanted.from(intent) }
    private val name by lazy { wanted.name(this) }
    private var draft: Draft? = null
    private var find = ""
    private var changing = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        @Suppress("UNCHECKED_CAST")
        (lastNonConfigurationInstance as? Pair<Int, Draft?>)?.let { if (it.first == Vault.round) draft = it.second }
    }

    /** For a new look or size of the letters, when Android builds the screen again. A new password is not lost then. */
    override fun onRetainNonConfigurationInstance(): Any = Vault.round to draft

    override fun noVault() = finish()

    override fun onStart() {
        if (typed != null) {
            Filling.isShown = true
            getSystemService(NotificationManager::class.java).cancel(FillService.SAVE_NOTE)
        }
        super.onStart()
    }

    override fun onDestroy() {
        if (isFinishing && typed != null && typed === Filling.typed) Filling.keep(null)
        super.onDestroy()
    }

    override fun locked() {
        draft = null
        find = ""
        super.locked()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (draft == null) return super.onBackPressed()
        draft = null
        show()
    }

    /** The list is short-lived, so it stays as it is until it is opened again. */
    override fun update() = Unit

    override fun show() {
        root.removeAllViews()
        val draft = draft
        when {
            isFinishing -> Unit
            Vault.entries == null -> showLocked("")
            draft != null -> showEdit(draft)
            intent.getBooleanExtra("save", false) -> showSave()
            intent.getBooleanExtra("all", false) || !fillAtOnce() -> showList()
        }
    }

    // filling in

    /** When there is nothing to choose. */
    private fun fillAtOnce(): Boolean {
        val fitting = Filling.fitting(this, wanted)
        val chosen = intent.getStringExtra("entry")
        if (chosen != null) fitting.find { it.first.id == chosen }?.let { fill(it.first); return true }
        if (wanted.fresh.isNotEmpty()) return false  // a new password may be wanted
        if (wanted.user == null && wanted.claimed == "") fitting.firstOrNull()?.let { if (Filling.isLast(wanted, it.first)) { fill(it.first); return true } }
        val only = fitting.singleOrNull() ?: return false
        if (only.second < 3 || wanted.site != "" && !wanted.site.startsWith("https://")) return false
        // once more at the same boxes: it was not the right one
        if (Filling.isLast(wanted, only.first)) return false
        fill(only.first)
        return true
    }

    private fun fill(entry: Entry) {
        val code = if (wanted.code != null && entry.codeSecret != "") Vault.codeNow(entry.codeSecret)?.first else null
        val password = wanted.password?.takeIf { entry.password != "" }
        @Suppress("DEPRECATION")  // the newer ones begin with Android 13
        val values = Dataset.Builder()
        var count = 0
        fun put(box: android.view.autofill.AutofillId?, text: String?) {
            if (box == null || text.isNullOrEmpty()) return
            @Suppress("DEPRECATION")
            values.setValue(box, AutofillValue.forText(text))
            count++
        }
        put(wanted.user, entry.user)
        put(password, entry.password)
        put(wanted.code, code)
        // when a password is changed the new one is typed, or made, by hand
        if (wanted.isSignUp) wanted.fresh.forEach { put(it, entry.password) }
        if (count == 0) {
            Toast.makeText(this, "\"${entry.title}\" has nothing for this box.", Toast.LENGTH_LONG).show()
            if (root.childCount == 0) showList()
            return
        }
        Filling.used(wanted, entry)
        handOver(values.build())
    }

    private fun handOver(values: Dataset) {
        // the line stays, for another login or the next code
        setResult(Activity.RESULT_OK, Intent().putExtra(AutofillManager.EXTRA_AUTHENTICATION_RESULT, values)
            .putExtra(AutofillManager.EXTRA_AUTHENTICATION_RESULT_EPHEMERAL_DATASET, true))
        finish()
    }

    private fun showList() {
        root.removeAllViews()
        val logins = Vault.entries?.filter { it.isLogin } ?: return
        val fitting = Filling.fitting(this, wanted).map { it.first }
        bar(if (wanted.isSignUp) "Sign up" else "Fill in").addView(pieces.icon(R.drawable.ui_add, "New login") { startDraft(wanted.typedUser, "") })
        fun line(text: String, size: Float = 15f) = root.addView(pieces.label(text, size, pieces.ink).apply { setPadding(dp(20), dp(2), dp(20), dp(6)) })
        line(name, 18f)
        if (wanted.site.startsWith("http://")) line("This page is not encrypted. Others in the same network can read what you send.")
        if (wanted.claimed != "") line("This app says that it shows ${wanted.claimed.substringAfter("://")}. Agneta cannot check that.")
        if (wanted.fresh.isNotEmpty()) root.addView(Button(this).apply {
            text = if (wanted.isSignUp && fitting.isEmpty()) "New login with a new password" else "Make a new password"
            isAllCaps = false
            textSize = 16f
            setOnClickListener { makeNew(fitting) }
        }, LinearLayout.LayoutParams(MATCH, WRAP).apply { setMargins(dp(16), dp(4), dp(16), dp(4)) })
        val rows = Rows(pieces, fitting)
        val nothing = pieces.label("", 16f, pieces.faint).apply { gravity = Gravity.CENTER; setPadding(dp(28), dp(40), dp(28), dp(40)) }
        val view = ListView(this).apply {
            adapter = rows
            divider = null
            setOnItemClickListener { _, _, position, _ -> (rows.getItem(position) as? Entry)?.let { when {
                it !in fitting || wanted.claimed != "" -> askToFill(it)
                wanted.isSignUp -> askOldOrNew(it)
                else -> fill(it)
            } } }
        }
        fun search(text: String) {
            find = text
            rows.all = if (text.isBlank()) fitting else logins
            rows.show(Part.All, text)
            nothing.text = if (text.isBlank()) "No login is saved for $name yet. Search for one above, or make one with the plus." else "Nothing found."
        }
        root.addView(EditText(this).apply {
            hint = "Search"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            imeOptions = EditorInfo.IME_ACTION_SEARCH or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            setText(find)
            addTextChangedListener(object : TextWatcher {
                override fun afterTextChanged(s: Editable) = search(s.toString())
                override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
                override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            })
        }, LinearLayout.LayoutParams(MATCH, WRAP).apply { marginStart = dp(16); marginEnd = dp(16) })
        root.addView(FrameLayout(this).apply {
            addView(view, FrameLayout.LayoutParams(MATCH, MATCH))
            addView(nothing, FrameLayout.LayoutParams(MATCH, WRAP))
        }, LinearLayout.LayoutParams(MATCH, 0, 1f))
        view.emptyView = nothing
        search(find)
    }

    /** The login was not saved for this place, so it is worth a second look. */
    private fun askToFill(entry: Entry) {
        val question = AlertDialog.Builder(this).setTitle("Fill in \"${entry.title}\"?").setNegativeButton("Cancel", null)
        if (wanted.claimed != "") {
            question.setMessage("It goes to the app $name:\n${wanted.app}\n\nThe app says that it shows this page, which Agneta cannot check:\n${wanted.claimed}" +
                if (Vault.siteScore(wanted.claimed, entry.url) == 0 && entry.url != "") "\n\nThe login was saved for:\n${entry.url}" else "")
                .setPositiveButton("Fill in") { _, _ -> fill(entry) }
        } else if (wanted.site == "") {
            val key = Apps.key(this, wanted.app)
            question.setMessage("It goes to the app $name:\n${wanted.app}" + if (key == null) "" else "\n\nAgneta can offer it there from now on.")
            if (key != null) question.setPositiveButton("Fill in and remember") { _, _ -> change(JSONObject().put("id", entry.id).put("program", key)) { fill(entry) } }
            question.setNeutralButton("Only this once") { _, _ -> fill(entry) }
        } else if (entry.url.isBlank()) {
            question.setMessage("It has no website yet. This page is ${wanted.site}.")
                .setPositiveButton("Fill in and remember") { _, _ -> change(JSONObject().put("id", entry.id).put("url", wanted.site)) { fill(entry) } }
                .setNeutralButton("Only this once") { _, _ -> fill(entry) }
        } else
            question.setMessage("It was saved for another website:\n${entry.url}\n\nThis page is:\n${wanted.site}\n\nA page that only looks right can be a trap.")
                .setPositiveButton("Fill in anyway") { _, _ -> fill(entry) }
        ask(question)
    }

    // keeping a login

    private fun newDraft(user: String, password: String) = Draft(null, Kind.Login).also {
        it["name"] = name
        it["url"] = wanted.site.ifEmpty { wanted.claimed.takeIf { c -> "://" in c } ?: "" }
        it["username"] = user
        it["password"] = password
    }

    private fun startDraft(user: String, password: String) {
        draft = newDraft(user, password)
        show()
    }

    private fun renew(entry: Entry, password: String) = change(JSONObject().put("id", entry.id).put("password", password)) {
        Vault.entries?.find { it.id == entry.id }?.let { fillNew(it, entry.password) }
    }

    private fun askOldOrNew(entry: Entry) = ask(AlertDialog.Builder(this).setTitle(listOf(entry.title, entry.user).filter { it != "" }.joinToString("\n"))
        .setMessage("This page asks for a new password. Should Agneta make one for this login, or fill in the one it has?")
        .setPositiveButton("Make a new one") { _, _ -> renew(entry, Vault.makePassword(Choices.recipe(this))) }
        .setNeutralButton("Fill in the old one") { _, _ -> fill(entry) }
        .setNegativeButton("Cancel", null))

    private fun makeNew(fitting: List<Entry>) {
        val password = Vault.makePassword(Choices.recipe(this))
        if (fitting.isEmpty()) return startDraft(wanted.typedUser, password)
        // it can be a page to change the password of a login that is there
        val names = fitting.map { listOf(it.title, it.user).filter { s -> s != "" }.joinToString("\n") } + "None of them, a new login"
        ask(AlertDialog.Builder(this).setTitle("Change the password of which login?").setItems(names.toTypedArray()) { _, i ->
            fitting.getOrNull(i)?.let { renew(it, password) } ?: startDraft(wanted.typedUser, password)
        })
    }

    private fun showEdit(draft: Draft) {
        bar("New login").addView(pieces.textButton(if (typed != null) "Save" else "Save and fill in") { save(draft) }.apply { typeface = Typeface.DEFAULT_BOLD })
        root.addView(EditPage(pieces, draft, foldersOf(Vault.entries ?: emptyList()), ::ask).view, LinearLayout.LayoutParams(MATCH, 0, 1f))
    }

    private fun save(draft: Draft) {
        val what = draft.change()
        if (wanted.site == "" && wanted.claimed == "") Apps.key(this, wanted.app)?.let { what.put("program", it) }
        change(what) {
            hideKeyboard()
            this.draft = null
            Vault.entries?.find { it.id == draft.id }?.let { if (typed != null) saved() else fillNew(it) }
        }
    }

    /** Where a password is changed the boxes for a new one get the new one, and the old box the one before. */
    private fun fillNew(entry: Entry, old: String = "") {
        if (old == "" && wanted.isSignUp || wanted.fresh.isEmpty()) return fill(entry)
        val values = @Suppress("DEPRECATION") Dataset.Builder()
        @Suppress("DEPRECATION")
        wanted.fresh.forEach { values.setValue(it, AutofillValue.forText(entry.password)) }
        if (old != "") {
            @Suppress("DEPRECATION")
            wanted.password?.let { values.setValue(it, AutofillValue.forText(old)) }
            Toast.makeText(this, "Agneta has the new password. Now submit the page so the site has it too. The old one is kept under Earlier values.", Toast.LENGTH_LONG).show()
        }
        handOver(values.build())
    }

    private fun showSave() {
        val typed = typed ?: return finish()
        val fitting = Filling.fitting(this, wanted).map { it.first }
        val ofUser = fitting.filter { typed.user == "" || it.user == "" || it.user.equals(typed.user, true) }
        if (ofUser.any { it.password == typed.password }) {
            Toast.makeText(this, "Agneta has this login already.", Toast.LENGTH_SHORT).show()
            return finish()
        }
        val screen = Screen(this)
        root.addView(screen.view, LinearLayout.LayoutParams(MATCH, MATCH))
        screen.title("Save this login?")
        screen.text(listOf(name, typed.user).filter { it != "" }.joinToString("\n"))
        val isClaimed = wanted.claimed != ""
        if (isClaimed) screen.text("It was typed into the app ${wanted.app}. The app says that it showed ${wanted.claimed}, which Agneta cannot check.")
        for (entry in ofUser.take(4)) screen.button("New password for \"${entry.title}\"" + if (entry.user != "") "\n${entry.user}" else "") {
            fun replace() = change(JSONObject().put("id", entry.id).put("password", typed.password).apply { if (entry.user == "") put("username", typed.user) }) { saved() }
            if (!isClaimed) replace()
            else ask(AlertDialog.Builder(this).setTitle("Replace the password of \"${entry.title}\"?").setMessage("Only do this when you changed it in that app just now.")
                .setPositiveButton("Replace") { _, _ -> replace() }.setNegativeButton("Cancel", null))
        }
        screen.button(if (ofUser.isEmpty()) "Save it" else "Save it as a new login") { if (isClaimed) startDraft(typed.user, typed.password) else save(newDraft(typed.user, typed.password)) }
        screen.button("Not now") { finish() }
        if (ofUser.isNotEmpty()) screen.text("The old password is kept under Earlier values.")
    }

    private fun saved() {
        Toast.makeText(this, if (store.others.isEmpty()) "Saved." else "Saved. It goes to your other devices with the next sync.", Toast.LENGTH_SHORT).show()
        finish()
    }

    private fun change(what: JSONObject, done: () -> Unit) {
        if (changing) return
        changing = true
        val round = Vault.round
        Vault.change(this, what) { problem ->
            changing = false
            if (problem != null) Toast.makeText(this, "The change was not saved. $problem", Toast.LENGTH_LONG).show()
            else if (round == Vault.round && !isDestroyed) done()
        }
    }
}
