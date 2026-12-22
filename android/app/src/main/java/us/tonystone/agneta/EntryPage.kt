package us.tonystone.agneta

import android.graphics.Typeface
import android.net.Uri
import android.text.TextUtils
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
                private val files: Files, private val openFile: (Attached) -> Unit, private val dropProgram: (String) -> Unit) {
    /** What the page asks of the screen for the files of the entry. */
    interface Files {
        fun add()
        fun drop(attached: Attached)
        fun isHere(attached: Attached): Boolean
    }

    private val column = LinearLayout(pieces.activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(pieces.dp(8), pieces.dp(8), pieces.dp(8), pieces.dp(24))
    }
    val view = ScrollView(pieces.activity).apply { addView(column) }
    private val hiders = mutableListOf<() -> Unit>()
    private val filesHere = entry.attachments.map(files::isHere)
    private var tick: Runnable? = null

    init {
        entry.card?.let { card -> group("Card") { cardFields(card) } }
        if (entry.kind == Kind.Person) group("Person") {
            for (name in PERSON_FIELDS) entry.more[name]?.let {
                field(FIELD_NAMES.getValue(name), if (name == "birthday") birthday(it) else it, types = true)
            }
        }
        val (emails, extras) = entry.extra.filter { it.second != "" }.partition { (name, _) ->
            entry.isLogin && (name.equals("Email", true) || name.equals("Email address", true))
        }
        group("Sign-in") {
            if (entry.user != "") field("User name", entry.user, types = true)
            for ((name, value) in emails) field(name, value)
            if (entry.password != "") field("Password", entry.password, hidden = true, types = true)
            if (entry.codeSecret != "") codeField(entry.codeSecret)
            if (entry.passkey != "") field("Passkey", "For " + Passkeys.siteOf(entry.passkey), copies = false)
        }
        if (entry.url != "") group("Website") {
            val row = field("Website", entry.url, types = true, heading = false)
            webAddress(entry.url)?.let { address -> row.addView(pieces.icon(R.drawable.ui_open_website, "Open the website") { browse(address) }) }
        }
        // the folder before the notes of a login, as on the computer
        if (entry.isLogin && entry.group != "") group("Folder") { field("Folder", entry.group, copies = false, heading = false) }
        if (entry.notes != "") {
            val name = if (entry.isNote) "Note" else "Notes"
            group(name) { field(name, entry.notes, multiline = true, heading = false) }
        }
        group("Other fields") {
            for ((name, value) in extras) field(name, value, multiline = '\n' in value || '\r' in value)
        }
        if (!entry.isLogin && entry.group != "") group("Folder") { field("Folder", entry.group, copies = false, heading = false) }
        group("Files") { files() }
        group("Offered in these apps and programs") { programs() }
        if (entry.earlier.isNotEmpty()) group("History") { earlier() }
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

    private fun group(heading: String, content: LinearLayout.() -> Unit) {
        val card = pieces.card(heading)
        card.content()
        if (card.childCount > 1) column.addView(card)
    }

    fun availabilityChanged() = entry.attachments.map(files::isHere) != filesHere

    /** Each opens with a tap; one not here yet says so. */
    private fun LinearLayout.files() {
        if (entry.attachments.size > 1)
            addView(pieces.textButton("View files") { openFile(entry.attachments.first()) }, LinearLayout.LayoutParams(WRAP, WRAP))
        for ((index, attached) in entry.attachments.withIndex()) {
            val size = if (attached.size > 0) "  (${Formatter.formatShortFileSize(pieces.activity, attached.size)})" else ""
            val here = filesHere[index]
            val row = LinearLayout(pieces.activity).apply { gravity = Gravity.CENTER_VERTICAL; minimumHeight = pieces.dp(48) }
            row.addView(pieces.label(attached.name + size + if (here) "" else "\nOn the computer, comes with the next sync", 17f, if (here) pieces.ink else pieces.faint),
                LinearLayout.LayoutParams(0, WRAP, 1f))
            row.isClickable = true
            row.isFocusable = true
            row.contentDescription = "Open ${attached.name}"
            row.setOnClickListener { openFile(attached) }
            row.addView(pieces.icon(R.drawable.ui_delete, "Take off: ${attached.name}") { files.drop(attached) })
            addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        }
        addView(pieces.textButton("Add a file...") { files.add() }.apply {
            setCompoundDrawablesRelativeWithIntrinsicBounds(R.drawable.ui_add, 0, 0, 0)
            compoundDrawableTintList = pieces.ink
            compoundDrawablePadding = pieces.dp(8)
            setPadding(0, 0, pieces.dp(12), 0)
        }, LinearLayout.LayoutParams(WRAP, WRAP).apply { topMargin = pieces.dp(4) })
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

    private fun LinearLayout.cardFields(card: CardFacts) {
        val brand = if (card.brand != "") ", ${card.brand}" else ""
        entry.more["cardnumber"]?.let { field("Card number$brand", it, hidden = true, types = true, shownAs = card.grouped, dots = card.masked) }
        if (card.shownDate != "") field(if (card.isExpired) "Good through (expired)" else "Good through", card.shownDate, types = true)
        entry.more["holder"]?.let { field("Name on the card", it, types = true) }
        entry.more["cardcode"]?.let { field("Security code", it, hidden = true, types = true) }
        entry.more["pin"]?.let { field("PIN", it, hidden = true, types = true) }
    }

    /** A hidden one shows dots until it is tapped. */
    private fun LinearLayout.field(name: String, value: String, copies: Boolean = true, hidden: Boolean = false, types: Boolean = false, at: Int = -1,
                      shownAs: String = value, dots: String = DOTS, multiline: Boolean = false, heading: Boolean = true): LinearLayout {
        val part = LinearLayout(pieces.activity).apply { orientation = LinearLayout.VERTICAL }
        if (heading) part.addView(pieces.label(name, 13f, pieces.faint))
        val row = LinearLayout(pieces.activity)
        val text = pieces.label(if (hidden) dots else shownAs, 17f, pieces.ink).apply { gravity = Gravity.CENTER_VERTICAL; minimumHeight = pieces.dp(48) }
        if (!hidden) {
            text.setTextIsSelectable(true)
            if (!multiline) {
                text.isSingleLine = true
                text.ellipsize = TextUtils.TruncateAt.END
                text.isFocusableInTouchMode = false
                text.setOnClickListener {
                    val expanded = text.maxLines != 1
                    if (expanded || (text.layout?.getEllipsisCount(0) ?: 0) > 0) {
                        text.isSingleLine = expanded
                        text.ellipsize = if (expanded) TextUtils.TruncateAt.END else null
                    }
                }
            }
        }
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
        addView(part, at, LinearLayout.LayoutParams(MATCH, WRAP).apply { topMargin = pieces.dp(4) })
        return row
    }

    /** Types it on a computer. A long press picks another computer. */
    private fun keyboard(name: String, value: () -> String?) =
        pieces.icon(R.drawable.ic_keyboard, "Type on a computer: $name") { value()?.let { type(name, it, false) } }.apply {
            setOnLongClickListener { value()?.let { type(name, it, true) }; true }
        }

    private fun LinearLayout.codeField(secret: String) {
        if (Vault.codeNow(secret) == null) {
            field("Setup key (no codes can be made from it)", secret, hidden = true)
            return
        }
        val row = field("One-time code", "", copies = false, multiline = true)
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
    private fun LinearLayout.programs() {
        for (key in entry.programs) {
            val name = when {
                key.startsWith("android:") -> Apps.name(pieces.activity, key.removePrefix("android:").substringBefore(':'))
                key.startsWith("site:") -> key.removePrefix("site:")
                // a window of a program on the computer, by its title
                key.startsWith("window:") -> key.removePrefix("window:").let { "${it.substringBefore('|')}, window \"${it.substringAfter('|')}\"" }
                else -> key
            }
            val row = LinearLayout(pieces.activity).apply { gravity = Gravity.CENTER_VERTICAL }
            row.addView(pieces.label(name, 17f, pieces.ink).apply { minimumHeight = pieces.dp(48); gravity = Gravity.CENTER_VERTICAL },
                LinearLayout.LayoutParams(0, WRAP, 1f))
            row.addView(pieces.icon(R.drawable.ui_delete, "Stop offering it in $name") { dropProgram(key) })
            addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        }
    }

    /** Behind a button, as they are many at times and seldom wanted. The newest comes first. */
    private fun LinearLayout.earlier() {
        val button = pieces.label("Earlier values (${entry.earlier.size})", 16f, pieces.ink).apply {
            typeface = Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = pieces.dp(48)
            isClickable = true
            setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, R.drawable.ic_more, 0)
            compoundDrawablePadding = pieces.dp(4)
            compoundDrawableTintList = pieces.ink
        }
        addView(button, LinearLayout.LayoutParams(WRAP, WRAP).apply { topMargin = pieces.dp(4) })
        button.setOnClickListener {
            button.setOnClickListener(null)
            button.isClickable = false
            button.setCompoundDrawables(null, null, null, null)
            var at = indexOfChild(button) + 1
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
                else field(if (until == null) name else "$name, until $until", old.value, hidden = old.field in SECRET_FIELDS, at = at++, shownAs = shown, multiline = old.field == "notes" || '\n' in old.value || '\r' in old.value)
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
