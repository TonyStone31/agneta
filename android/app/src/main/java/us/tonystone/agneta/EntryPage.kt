package us.tonystone.agneta

import android.graphics.Typeface
import android.net.Uri
import android.text.format.Formatter
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

/** Everything the vault has for one entry, to read and to copy. */
class EntryPage(private val pieces: Pieces, private val entry: Entry, private val copy: (String, String) -> Unit,
                private val type: (String, String, Boolean) -> Unit, private val browse: (Uri) -> Unit, trash: () -> Unit,
                private val files: Files, private val dropProgram: (String) -> Unit) {
    /** What the page asks of the screen for the files of the entry. */
    interface Files {
        fun open(attached: Attached)
        fun add()
        fun drop(attached: Attached)
        fun isHere(attached: Attached): Boolean
    }

    private val column = LinearLayout(pieces.activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(pieces.dp(20), pieces.dp(8), pieces.dp(8), pieces.dp(24))
    }
    val view = ScrollView(pieces.activity).apply { addView(column) }
    private val hiders = mutableListOf<() -> Unit>()
    private var tick: Runnable? = null

    init {
        entry.card?.let(::cardFields)
        if (entry.kind == Kind.Person) for (name in PERSON_FIELDS) entry.more[name]?.let { field(FIELD_NAMES.getValue(name), if (name == "birthday") birthday(it) else it, types = true) }
        if (entry.user != "") field("User name", entry.user, types = true)
        if (entry.password != "") field("Password", entry.password, hidden = true, types = true)
        if (entry.codeSecret != "") codeField(entry.codeSecret)
        if (entry.passkey != "") field("Passkey", "For " + Passkeys.siteOf(entry.passkey), copies = false)
        if (entry.url != "") {
            val row = field("Website", entry.url, types = true)
            webAddress(entry.url)?.let { address -> row.addView(pieces.icon(R.drawable.ui_open_website, "Open the website") { browse(address) }) }
        }
        // the folder before the notes of a login, as on the computer
        if (entry.isLogin && entry.group != "") field("Folder", entry.group, copies = false)
        if (entry.notes != "") field(if (entry.isNote) "Note" else "Notes", entry.notes)
        for ((name, value) in entry.extra) if (value != "") field(name, value)
        if (!entry.isLogin && entry.group != "") field("Folder", entry.group, copies = false)
        files()
        if (entry.programs.isNotEmpty()) programs()
        if (entry.earlier.isNotEmpty()) earlier()
        val dates = listOf("Password from" to entry.passwordSet, "Changed" to entry.modified, "Added" to entry.created)
            .mapNotNull { (what, stamp) -> day(stamp)?.let { "$what $it" } }
        if (dates.isNotEmpty()) column.addView(pieces.label(dates.joinToString("\n"), 13f, pieces.faint).apply { setPadding(0, pieces.dp(24), 0, 0) })
        column.addView(pieces.textButton("Move to the trash...") { trash() }.apply {
            setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ui_delete, 0, 0, 0)
            compoundDrawableTintList = pieces.ink
            compoundDrawablePadding = pieces.dp(8)
            setPadding(0, 0, pieces.dp(12), 0)
        }, LinearLayout.LayoutParams(WRAP, WRAP).apply { topMargin = pieces.dp(16) })
    }

    /** Each opens with a tap; one not here yet says so. A long press takes it off. */
    private fun files() {
        if (entry.attachments.isNotEmpty())
            column.addView(pieces.label("Files", 13f, pieces.faint).apply { setPadding(0, pieces.dp(14), 0, 0) })
        for (attached in entry.attachments) {
            val size = if (attached.size > 0) "  (${Formatter.formatShortFileSize(pieces.activity, attached.size)})" else ""
            val here = files.isHere(attached)
            val row = LinearLayout(pieces.activity).apply { gravity = Gravity.CENTER_VERTICAL; minimumHeight = pieces.dp(48) }
            row.addView(pieces.label(attached.name + size + if (here) "" else "\nOn the computer, comes with the next sync", 17f, if (here) pieces.ink else pieces.faint),
                LinearLayout.LayoutParams(0, WRAP, 1f))
            row.isClickable = true
            row.isFocusable = true
            row.contentDescription = "Open ${attached.name}"
            row.setOnClickListener { files.open(attached) }
            row.addView(pieces.icon(R.drawable.ui_delete, "Take off: ${attached.name}") { files.drop(attached) })
            column.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        }
        column.addView(pieces.textButton("Add a file...") { files.add() }.apply {
            setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ui_add, 0, 0, 0)
            compoundDrawableTintList = pieces.ink
            compoundDrawablePadding = pieces.dp(8)
            setPadding(0, 0, pieces.dp(12), 0)
        }, LinearLayout.LayoutParams(WRAP, WRAP).apply { topMargin = pieces.dp(8) })
    }

    /** The app is in sight again. */
    fun start() = tick?.let { stop(); it.run() }

    fun stop() {
        tick?.let(Talks.main::removeCallbacks)
    }

    /** Shown passwords are dots again. */
    fun hide() = hiders.forEach { it() }

    private fun day(stamp: String): String? = runCatching {
        DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withZone(ZoneId.systemDefault()).format(Instant.parse(stamp))
    }.getOrNull()

    private fun birthday(stored: String): String = runCatching { DateTimeFormatter.ofLocalizedDate(FormatStyle.LONG).format(LocalDate.parse(stored)) }.getOrDefault(stored)

    private fun cardFields(card: CardFacts) {
        val brand = if (card.brand != "") ", ${card.brand}" else ""
        entry.more["cardnumber"]?.let { field("Card number$brand", it, hidden = true, types = true, shownAs = card.grouped, dots = card.masked) }
        if (card.shownDate != "") field(if (card.isExpired) "Good through (expired)" else "Good through", card.shownDate, types = true)
        entry.more["holder"]?.let { field("Name on the card", it, types = true) }
        entry.more["cardcode"]?.let { field("Security code", it, hidden = true, types = true) }
        entry.more["pin"]?.let { field("PIN", it, hidden = true, types = true) }
    }

    /** A hidden one shows dots until it is tapped. */
    private fun field(name: String, value: String, copies: Boolean = true, hidden: Boolean = false, types: Boolean = false, at: Int = -1,
                      shownAs: String = value, dots: String = DOTS): LinearLayout {
        val part = LinearLayout(pieces.activity).apply { orientation = LinearLayout.VERTICAL }
        part.addView(pieces.label(name, 13f, pieces.faint).apply { setPadding(0, pieces.dp(14), 0, 0) })
        val row = LinearLayout(pieces.activity)
        val text = pieces.label(if (hidden) dots else shownAs, 17f, pieces.ink).apply { gravity = Gravity.CENTER_VERTICAL; minimumHeight = pieces.dp(48) }
        if (!hidden) text.setTextIsSelectable(true)
        row.addView(text, LinearLayout.LayoutParams(0, WRAP, 1f))
        if (hidden) {
            text.typeface = Typeface.MONOSPACE
            val unseen = if (dots == DOTS) "hidden" else "hidden, ends in ${dots.takeLast(4)}"
            text.contentDescription = unseen
            var shown = false
            val eye = pieces.icon(R.drawable.ui_reveal, "Show: $name") {}
            fun show(now: Boolean) {
                shown = now
                text.text = if (now) shownAs else dots
                text.contentDescription = if (now) null else unseen
                eye.setImageResource(if (now) R.drawable.ui_hide else R.drawable.ui_reveal)
                eye.contentDescription = if (now) "Hide: $name" else "Show: $name"
            }
            eye.setOnClickListener { show(!shown) }
            text.setOnClickListener { show(!shown) }
            hiders += { show(false) }
            row.addView(eye)
        }
        if (types) row.addView(keyboard(name) { value })
        if (copies) row.addView(pieces.icon(R.drawable.ui_copy, "Copy: $name") { copy(name, value) })
        part.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        column.addView(part, at, LinearLayout.LayoutParams(MATCH, WRAP))
        return row
    }

    /** Types it on a computer. A long press picks another computer. */
    private fun keyboard(name: String, value: () -> String?) =
        pieces.icon(R.drawable.ic_keyboard, "Type on a computer: $name") { value()?.let { type(name, it, false) } }.apply {
            setOnLongClickListener { value()?.let { type(name, it, true) }; true }
        }

    private fun codeField(secret: String) {
        if (Vault.codeNow(secret) == null) {
            field("Setup key (no codes can be made from it)", secret, hidden = true)
            return
        }
        val row = field("One-time code", "", copies = false)
        val text = row.getChildAt(0) as TextView
        text.setTextIsSelectable(false)
        text.textSize = 24f
        text.typeface = Typeface.DEFAULT_BOLD
        val glass = HourglassView(pieces)
        row.addView(glass, LinearLayout.LayoutParams(pieces.dp(88), pieces.dp(48)))
        row.addView(keyboard("One-time code") { Vault.codeNow(secret)?.first })
        row.addView(pieces.icon(R.drawable.ui_copy, "Copy: One-time code") { Vault.codeNow(secret)?.let { copy("One-time code", it.first) } })
        tick = object : Runnable {
            override fun run() {
                val (code, _, period) = Vault.codeNow(secret) ?: return
                text.text = code.chunked(3).joinToString(" ")
                glass.run(period)
                Talks.main.postDelayed(this, 1000)
            }
        }
    }

    /** Where it is offered without a website: apps on the phone, programs on the computer, and sites remembered by name. */
    private fun programs() {
        column.addView(pieces.label("Offered in these apps and programs", 13f, pieces.faint).apply { setPadding(0, pieces.dp(14), 0, 0) })
        for (key in entry.programs) {
            val name = when {
                key.startsWith("android:") -> Apps.name(pieces.activity, key.removePrefix("android:").substringBefore(':'))
                key.startsWith("site:") -> key.removePrefix("site:")
                else -> key
            }
            val row = LinearLayout(pieces.activity).apply { gravity = Gravity.CENTER_VERTICAL }
            row.addView(pieces.label(name, 17f, pieces.ink).apply { minimumHeight = pieces.dp(48); gravity = Gravity.CENTER_VERTICAL },
                LinearLayout.LayoutParams(0, WRAP, 1f))
            row.addView(pieces.icon(R.drawable.ui_delete, "Stop offering it in $name") { dropProgram(key) })
            column.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        }
    }

    /** Behind a button, as they are many at times and seldom wanted. The newest comes first. */
    private fun earlier() {
        val button = pieces.label("Earlier values (${entry.earlier.size})", 16f, pieces.ink).apply {
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = pieces.dp(48)
            isClickable = true
            setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, R.drawable.ic_more, 0)
            compoundDrawablePadding = pieces.dp(4)
            compoundDrawableTintList = pieces.ink
        }
        column.addView(button, LinearLayout.LayoutParams(WRAP, WRAP).apply { topMargin = pieces.dp(14) })
        button.setOnClickListener {
            button.setOnClickListener(null)
            button.isClickable = false
            button.setCompoundDrawables(null, null, null, null)
            var at = column.indexOfChild(button) + 1
            for (old in entry.earlier.asReversed()) {
                val name = FIELD_NAMES[old.field] ?: old.field
                val until = day(old.until)
                val shown = when (old.field) {
                    "cardnumber" -> Vault.card(old.value, "").grouped
                    "expiry" -> Vault.card("", old.value).shownDate
                    "birthday" -> birthday(old.value)
                    else -> old.value
                }
                // a passkey's key is of no use to the eye
                if (old.field == "passkey") field(if (until == null) name else "$name, until $until", "For " + Passkeys.siteOf(old.value), copies = false, at = at++)
                else field(if (until == null) name else "$name, until $until", old.value, hidden = old.field in SECRET_FIELDS, at = at++, shownAs = shown)
            }
        }
    }

    private companion object {
        const val DOTS = "••••••••••"
    }
}

val FIELD_NAMES = mapOf("name" to "Name", "url" to "Website", "username" to "User name", "password" to "Password", "totp" to "Setup key",
    "notes" to "Notes", "group" to "Folder",
    "holder" to "Name on the card", "cardnumber" to "Card number", "expiry" to "Good through", "cardcode" to "Security code", "pin" to "PIN",
    "firstname" to "First name", "middlename" to "Middle name", "lastname" to "Last name", "company" to "Company", "birthday" to "Birthday",
    "email" to "Email", "phone" to "Phone", "street" to "Street", "street2" to "Street, second line", "city" to "City",
    "region" to "State or region", "postcode" to "ZIP or postal code", "country" to "Country", "passkey" to "Passkey")

// CardFields, PersonFields and SecretFields in vaultstore.pas
val CARD_FIELDS = listOf("holder", "cardnumber", "expiry", "cardcode", "pin")
val PERSON_FIELDS = listOf("firstname", "middlename", "lastname", "company", "birthday", "email", "phone", "street", "street2", "city", "region", "postcode", "country")
val SECRET_FIELDS = listOf("password", "totp", "cardnumber", "cardcode", "pin", "passkey")

fun fullName(value: (String) -> String?) = listOf("firstname", "middlename", "lastname").mapNotNull { value(it)?.trim()?.ifEmpty { null } }.joinToString(" ")

/** For the browser. Null for what is no address of a web site. */
fun webAddress(url: String): Uri? {
    val address = Uri.parse(if ("://" in url) url else "https://$url")
    return address.takeIf { it.scheme?.lowercase() in listOf("http", "https") && !it.host.isNullOrEmpty() }
}

/** Everything a page shows of an entry. */
private val Entry.values get() = listOf(kind, more, favorite, name, url, user, password, codeSecret, notes, group, extra, attachments, programs,
    earlier.map { listOf(it.until, it.field, it.value) }, created, modified, passwordSet, passkey)

fun Entry.isSameAs(other: Entry) = values == other.values
