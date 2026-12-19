package us.tonystone.agneta

import android.app.AlertDialog
import android.graphics.Typeface
import android.text.Editable
import android.text.InputFilter
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.ViewTreeObserver
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.widget.CheckBox
import android.widget.DatePicker
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import org.json.JSONObject
import java.text.Collator
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** What was typed for an entry and is not saved yet. It lives in memory only, and not past a lock. */
class Draft(private val entry: Entry?, val kind: Kind, folder: String = "") {
    val isNote get() = kind == Kind.Note
    val id = entry?.id ?: Vault.newId()
    val isNew = entry == null
    /** For the bar: the name it had when the editing began. */
    val title = entry?.title ?: "Edit"
    /** The cursor could come between the two characters of such a line break, so the field has only the second. */
    private val twoPartBreaks = entry != null && "\r\n" in entry.notes && entry.notes == entry.notes.replace("\r\n", "\n").replace("\n", "\r\n")
    private val before = if (entry == null) mapOf("group" to folder) else mapOf("name" to entry.name, "url" to entry.url, "username" to entry.user,
        "password" to entry.password, "totp" to entry.codeSecret, "notes" to if (twoPartBreaks) entry.notes.replace("\r\n", "\n") else entry.notes, "group" to entry.group) + entry.more
    private val now = before.toMutableMap()

    // where the cursor is
    var focus: String? = null
    var cursor = 0
    var scroll = 0

    operator fun get(field: String) = now[field] ?: ""
    operator fun set(field: String, value: String) { now[field] = value }

    /** The name it gets when none was typed. */
    private fun name() = this["name"].trim().ifEmpty {
        when (kind) {
            Kind.Card -> this["cardnumber"].filter { it in '0'..'9' }.let { if (it == "") "" else Vault.card(it, "").brand.ifEmpty { "Bank card" } + if (it.length >= 8) " " + it.takeLast(4) else "" }
            Kind.Person -> fullName(::get).ifEmpty { this["company"].trim() }
            else -> webAddress(this["url"].trim())?.host?.removePrefix("www.") ?: ""
        }
    }

    private fun isChanged(field: String) = this[field] != (before[field] ?: "")
    val isChanged: Boolean get() = now.keys.any(::isChanged)
    val lacksName: Boolean get() = name() == "" && (isNew || isChanged("name"))

    /** Something was typed for the date of a card that is no month and year. */
    val hasBadDate: Boolean get() = isChanged("expiry") && this["expiry"] != "" && Vault.card("", this["expiry"]).date == ""

    /** For Vault.change, with the values that are different and no others. */
    fun change() = JSONObject().put("id", id).also { change ->
        if (isNew) {
            change.put("new", true)
            change.put("kind", kind.key)
        } else if (Vault.entries?.none { it.id == id } == true) change.put("trash", false)  // the computer moved it there meanwhile
        for (field in now.keys + "name") {
            val value = when (field) {
                "name" -> if (isNew || isChanged(field)) name() else this[field]
                "password", "notes" -> this[field]
                "cardnumber" -> if (isChanged(field)) this[field].filter { it in '0'..'9' } else this[field]
                "expiry" -> if (isChanged(field)) Vault.card("", this[field]).date else this[field]
                else -> if (isChanged(field)) this[field].trim() else this[field]
            }
            if (if (isNew) value != "" else value != (before[field] ?: ""))
                change.put(field, if (field == "notes" && twoPartBreaks) value.replace("\n", "\r\n") else value)
        }
    }
}

/** An entry to type in. The draft has what is in the fields at any time. */
class EditPage(private val pieces: Pieces, private val draft: Draft, private val folders: List<String>, private val ask: (AlertDialog.Builder) -> Unit,
               private val scan: (() -> Unit)? = null) {
    private val column = LinearLayout(pieces.activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(pieces.dp(16), pieces.dp(8), pieces.dp(8), pieces.dp(32))
        importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO_EXCLUDE_DESCENDANTS
    }
    val view = ScrollView(pieces.activity).apply { addView(column) }
    private val boxes = mutableMapOf<String, EditText>()
    private val hiders = mutableListOf<() -> Unit>()

    init {
        val words = InputType.TYPE_TEXT_FLAG_CAP_SENTENCES
        field("name", words)
        if (draft.kind == Kind.Card) cardFields()
        if (draft.kind == Kind.Person) personFields()
        // the others show these when they came with something in them
        fun wanted(field: String) = draft.kind == Kind.Login || draft[field] != ""
        if (wanted("username")) field("username", InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS)
        if (wanted("password")) generator(field("password", hidden = true))
        if (wanted("url")) field("url", InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or InputType.TYPE_TEXT_VARIATION_URI)
        if (wanted("totp")) {
            val row = field("totp", hidden = true)
            scan?.let { read -> row.addView(pieces.icon(R.drawable.ic_qr, "Read the QR code of the site from a picture") { read() }) }
            codeCheck()
        }
        folderChoice(field("group", words))
        field("notes", words or InputType.TYPE_TEXT_FLAG_MULTI_LINE)
        draft.focus?.let(boxes::get)?.run {
            requestFocus()
            setSelection(draft.cursor.coerceAtMost(length()))
        }
        view.post { view.scrollTo(0, draft.scroll) }
    }

    fun startTyping() = boxes["name"]?.run {
        requestFocus()
        // once the menu it was chosen from has gone, and not before
        viewTreeObserver.addOnWindowFocusChangeListener(object : ViewTreeObserver.OnWindowFocusChangeListener {
            override fun onWindowFocusChanged(focused: Boolean) {
                if (!focused) return
                viewTreeObserver.removeOnWindowFocusChangeListener(this)
                post { windowInsetsController?.show(WindowInsets.Type.ime()) }
            }
        })
    }

    fun askForName() = boxes["name"]?.run {
        requestFocus()
        error = "Give it a name first."
    }

    fun askForDate() = boxes["expiry"]?.run {
        requestFocus()
        error = "This needs a month and a year, as 04 and 31."
    }

    /** For when Android builds the screen again. */
    fun rememberPlace() {
        val box = boxes.entries.find { it.value.isFocused }
        draft.focus = box?.key
        draft.cursor = box?.value?.selectionStart?.coerceAtLeast(0) ?: 0
        draft.scroll = view.scrollY
    }

    /** Shown passwords are dots again. */
    fun hide() = hiders.forEach { it() }

    /** Pasted text leaves its colors and letter sizes behind. */
    private class Box(pieces: Pieces) : EditText(pieces.activity) {
        override fun onTextContextMenuItem(id: Int) = super.onTextContextMenuItem(if (id == android.R.id.paste) android.R.id.pasteAsPlainText else id)
    }

    /** Returns the row, for the buttons that belong to it. kind is what Android wants to know for its keyboard. */
    private fun field(field: String, kind: Int = 0, hidden: Boolean = false, startsShown: Boolean = false): LinearLayout {
        val name = when {
            field == "notes" && draft.isNote -> "Note"
            field == "name" && draft.kind in listOf(Kind.Card, Kind.Person) -> "Name in the list"
            else -> FIELD_NAMES.getValue(field)
        }
        val isNumber = kind and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_NUMBER
        fun typeOf(shown: Boolean) = when {
            isNumber -> if (shown) kind else kind or InputType.TYPE_NUMBER_VARIATION_PASSWORD
            !hidden -> if (kind and InputType.TYPE_MASK_CLASS != 0) kind else InputType.TYPE_CLASS_TEXT or kind
            shown -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            else -> InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
        }
        val box = Box(pieces).apply {
            id = View.generateViewId()
            textSize = 17f
            minimumHeight = pieces.dp(48)
            inputType = typeOf(!hidden)
            imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_FULLSCREEN
            setText(draft[field])
            if (field == "notes") {
                minLines = 4
                gravity = Gravity.TOP or Gravity.START
            } else filters += oneLine
            addTextChangedListener(object : TextWatcher {
                override fun afterTextChanged(s: Editable) { draft[field] = s.toString() }
                override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
                override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            })
        }
        boxes[field] = box
        column.addView(pieces.label(name, 13f, pieces.faint).apply { labelFor = box.id; setPadding(pieces.dp(4), pieces.dp(14), 0, 0) })
        val row = LinearLayout(pieces.activity).apply { gravity = Gravity.CENTER_VERTICAL }
        row.addView(box, LinearLayout.LayoutParams(0, WRAP, 1f))
        if (hidden) {
            val eye = pieces.icon(R.drawable.ui_reveal, "Show: $name") {}
            var shown = false
            fun show(now: Boolean) {
                if (shown == now) return
                shown = now
                val (from, to) = box.selectionStart to box.selectionEnd
                box.inputType = typeOf(now)
                if (from >= 0) box.setSelection(from, to)
                eye.setImageResource(if (now) R.drawable.ui_hide else R.drawable.ui_reveal)
                eye.contentDescription = if (now) "Hide: $name" else "Show: $name"
            }
            eye.setOnClickListener { show(!shown) }
            hiders += { show(false) }
            row.addView(eye)
            if (startsShown) show(true)
        }
        column.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        return row
    }

    private fun cardFields() {
        val number = InputType.TYPE_CLASS_NUMBER
        // a new number is easier to compare with the card when it can be seen
        field("cardnumber", number, hidden = true, startsShown = draft.isNew)
        numberCheck()
        field("holder", InputType.TYPE_TEXT_FLAG_CAP_WORDS or InputType.TYPE_TEXT_VARIATION_PERSON_NAME)
        cardDate()
        field("cardcode", number, hidden = true, startsShown = draft.isNew)
        field("pin", number, hidden = true, startsShown = draft.isNew)
    }

    /** Says whose card it is, and when the number cannot be right. It is kept all the same. */
    private fun numberCheck() {
        val box = boxes.getValue("cardnumber")
        val says = pieces.label("", 14f, pieces.faint).apply {
            setPadding(pieces.dp(4), 0, pieces.dp(8), 0)
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        fun check() {
            val card = Vault.card(draft["cardnumber"], "")
            val isOdd = draft["cardnumber"] != "" && !card.fits && !box.isFocused
            says.text = listOf(card.brand, if (isOdd) "This number does not look right. Compare it with the card. It can be saved anyway." else "").filter { it != "" }.joinToString("\n")
            says.visibility = if (says.text.isEmpty()) View.GONE else View.VISIBLE
        }
        check()
        box.setOnFocusChangeListener { _, _ -> check() }
        box.addTextChangedListener(object : TextWatcher {
            override fun afterTextChanged(s: Editable) = check()
            override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
        })
        column.addView(says)
    }

    /** A box for the month and one for the year. The draft has both as they are typed, like 4/31. */
    private fun cardDate() {
        val known = Vault.card("", draft["expiry"])
        val parts = (if (known.date != "") known.shownDate else draft["expiry"]).split('/')
        fun box(name: String, text: String) = Box(pieces).apply {
            id = View.generateViewId()
            textSize = 17f
            minimumHeight = pieces.dp(48)
            inputType = InputType.TYPE_CLASS_NUMBER
            imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI or EditorInfo.IME_FLAG_NO_FULLSCREEN
            hint = name
            setText(text)
            gravity = Gravity.CENTER_HORIZONTAL
        }
        val month = box("Month", parts[0])
        val year = box("Year", parts.getOrElse(1) { "" })
        month.filters += InputFilter.LengthFilter(2)
        year.filters += InputFilter.LengthFilter(4)
        boxes["expiry"] = month
        boxes["year"] = year
        val typed = object : TextWatcher {
            override fun afterTextChanged(s: Editable) {
                month.error = null
                draft["expiry"] = if (month.length() + year.length() == 0) "" else "${month.text}/${year.text}"
                // on to the year after 04, or a 4 that no other digit can follow
                if (month.isFocused && s === month.text && (month.length() == 2 || month.text.toString().toIntOrNull() in 2..9) && year.length() == 0) year.requestFocus()
            }
            override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
        }
        month.addTextChangedListener(typed)
        year.addTextChangedListener(typed)
        column.addView(pieces.label(FIELD_NAMES.getValue("expiry"), 13f, pieces.faint).apply { setPadding(pieces.dp(4), pieces.dp(14), 0, 0) })
        column.addView(LinearLayout(pieces.activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            addView(month, LinearLayout.LayoutParams(pieces.dp(88), WRAP))
            addView(pieces.label("/", 20f, pieces.faint).apply { importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO })
            addView(year, LinearLayout.LayoutParams(pieces.dp(104), WRAP))
        })
    }

    private fun personFields() {
        val name = InputType.TYPE_TEXT_FLAG_CAP_WORDS or InputType.TYPE_TEXT_VARIATION_PERSON_NAME
        val place = InputType.TYPE_TEXT_FLAG_CAP_WORDS or InputType.TYPE_TEXT_VARIATION_POSTAL_ADDRESS
        for (field in PERSON_FIELDS) when (field) {
            "firstname", "middlename", "lastname" -> field(field, name)
            "company" -> field(field, InputType.TYPE_TEXT_FLAG_CAP_WORDS)
            "birthday" -> birthday()
            "email" -> field(field, InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS)
            "phone" -> field(field, InputType.TYPE_CLASS_PHONE)
            "postcode" -> field(field, InputType.TYPE_TEXT_FLAG_CAP_CHARACTERS or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS or InputType.TYPE_TEXT_VARIATION_POSTAL_ADDRESS)
            else -> field(field, place)
        }
    }

    /** Picked from Android's calendar, so that it is one that can be read again. */
    private fun birthday() {
        val box = pieces.label("", 17f, pieces.ink).apply { gravity = Gravity.CENTER_VERTICAL; minimumHeight = pieces.dp(48); setPadding(pieces.dp(4), 0, 0, 0) }
        fun date() = runCatching { LocalDate.parse(draft["birthday"]) }.getOrNull()
        fun show() {
            val text = date()?.let { DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).format(it) } ?: draft["birthday"]
            box.text = text.ifEmpty { "Choose..." }
            box.contentDescription = "Birthday: " + text.ifEmpty { "none, tap to choose" }
        }
        box.setOnClickListener {
            val start = date() ?: LocalDate.of(1980, 1, 1)
            val picker = DatePicker(pieces.activity).apply { init(start.year, start.monthValue - 1, start.dayOfMonth, null) }
            ask(AlertDialog.Builder(pieces.activity).setView(picker)
                .setPositiveButton("OK") { _, _ ->
                    picker.clearFocus()
                    draft["birthday"] = LocalDate.of(picker.year, picker.month + 1, picker.dayOfMonth).toString()
                    show()
                }
                .setNeutralButton("No birthday") { _, _ -> draft["birthday"] = ""; show() }
                .setNegativeButton("Cancel", null))
        }
        show()
        column.addView(pieces.label(FIELD_NAMES.getValue("birthday"), 13f, pieces.faint).apply { setPadding(pieces.dp(4), pieces.dp(14), 0, 0) })
        column.addView(box, LinearLayout.LayoutParams(MATCH, WRAP))
    }

    private fun generator(row: LinearLayout) {
        val box = boxes.getValue("password")
        val panel = GeneratorPanel(pieces)
        panel.view.visibility = View.GONE
        panel.button("Use this password") {
            if (panel.password == "") return@button
            box.setText(panel.password)
            box.setSelection(box.length())
            panel.view.visibility = View.GONE
        }
        column.addView(panel.view, LinearLayout.LayoutParams(MATCH, WRAP).apply { setMargins(pieces.dp(4), pieces.dp(4), pieces.dp(8), 0) })
        row.addView(pieces.icon(R.drawable.ui_generate, "Make a new password") {
            if (panel.view.visibility == View.GONE) panel.make()
            panel.view.visibility = if (panel.view.visibility == View.GONE) View.VISIBLE else View.GONE
        })
    }

    /** What a QR code had. */
    fun putSetup(setup: String) = boxes["totp"]?.run {
        setText(setup)
        setSelection(length())
    }

    private fun codeCheck() {
        val problem = pieces.label("This gives no one-time codes. It has to be the secret, or the otpauth address, that the site shows.", 13f, pieces.faint)
            .apply { setPadding(pieces.dp(4), 0, pieces.dp(8), 0) }
        fun check() {
            problem.visibility = if (draft["totp"].isBlank() || Vault.codeNow(draft["totp"].trim()) != null) View.GONE else View.VISIBLE
        }
        check()
        boxes.getValue("totp").setOnFocusChangeListener { _, focused -> if (!focused) check() }
        column.addView(problem)
    }

    private fun folderChoice(row: LinearLayout) {
        if (folders.isEmpty()) return
        row.addView(pieces.icon(R.drawable.ic_more, "Choose a folder") {
            val names = (listOf("Without a folder") + folders).toTypedArray()
            ask(AlertDialog.Builder(pieces.activity).setTitle("Folder").setItems(names) { _, i -> boxes.getValue("group").setText(if (i == 0) "" else names[i]) })
        })
    }

    private companion object {
        /** A copied password often has a line break at its end. */
        val oneLine = InputFilter { source, start, end, _, _, _ ->
            val text = source.subSequence(start, end)
            if (text.none { it == '\n' || it == '\r' }) null else text.toString().trim('\n', '\r').replace(Regex("[\r\n]+"), " ")
        }
    }
}

/** All folders in use, in the order of a phone book. */
fun foldersOf(entries: List<Entry>): List<String> = entries.map { it.group }.filter { it != "" }.distinct().sortedWith(Collator.getInstance())
