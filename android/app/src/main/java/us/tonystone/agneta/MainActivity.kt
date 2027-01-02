package us.tonystone.agneta

import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Intent
import android.graphics.Typeface
import android.net.Uri
import android.os.Bundle
import android.os.PersistableBundle
import android.text.Editable
import android.text.InputType
import android.text.TextWatcher
import android.text.format.DateUtils
import android.view.Gravity
import android.view.View
import android.view.inputmethod.EditorInfo
import android.widget.EditText
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.ListView
import android.widget.PopupMenu
import android.widget.ScrollView
import android.widget.Toast
import org.json.JSONObject
import android.graphics.Color
import java.time.Duration
import java.time.Instant
import kotlin.concurrent.thread

/** The passwords: unlocking, the list, one entry, and changing it. */
class MainActivity : OpenActivity() {
    /** Where the reader is. It lives in memory only, and not past a lock. */
    private class Reading(val round: Int) {
        var find = ""
        var part: Part = Part.All
        var choosing = false
        /** A page of its own over the list: the trash, or the one-time codes. */
        var aside: Aside? = null
        var shown: Entry? = null
            set(value) {
                if (field?.id != value?.id) selectedFile = null
                field = value
            }
        var selectedFile: String? = null
        var savingFile: Attached? = null
        var row = 0
        var rowTop = 0
        /** The entry there, as the rows move when others come and go. */
        var rowId: String? = null
        var edit: Draft? = null
    }
    private enum class Aside { Trash, Codes, Audit, Maker }
    private var at = Reading(0)
    private var list: ListView? = null
    private var rows: Rows? = null
    /** Shows the list again as it was, with the entries of now. */
    private var updateList: (() -> Unit)? = null
    private var page: EntryPage? = null
    private var filesPage: FilesPage? = null
    private var codes: CodesPage? = null
    private var maker: MakerPage? = null
    private val importer by lazy { Importer(this, ::ask) { update() } }
    private val files by lazy { AttachedFiles(this, ::ask, ::change) { update() }.apply { entryId = { at.shown?.id } } }
    private var heart: ImageButton? = null
    private var editor: EditPage? = null
    private val keyboard by lazy { Keyboard(this, ::ask) }
    private val copies by lazy { CopySaver(this) { updateList?.invoke() } }
    private var changing = false
    private var statusShown: (() -> Unit)? = null
    private var statusLine: StatusLine? = null

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        at = (lastNonConfigurationInstance as? Reading)?.takeIf { it.round == Vault.round } ?: Reading(Vault.round)
        if (store.isPaired) ListenService.start(this)
        // built again, the intent is the old one
        if (state == null) {
            takeShared(intent)
            takeWish(intent)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        takeShared(intent)
        takeWish(intent)
    }

    /** What a row of the settings asked for, which needs the open vault and this page under it. */
    private var wish: String? = null

    private fun takeWish(intent: Intent?) {
        wish = intent?.getStringExtra(GO) ?: return
        intent.removeExtra(GO)
        if (Vault.entries != null) root.post(::grantWish)
    }

    private fun grantWish() {
        val what = wish ?: return
        if (Vault.entries == null || isFinishing) return
        wish = null
        when (what) {
            GO_KEYBOARD -> keyboard.addComputer()
            GO_SHARING -> startActivity(Intent(this, PeopleActivity::class.java))
        }
    }

    /** Only where the files are, until the vault is open: nothing of them is read before. */
    private fun takeShared(intent: Intent?) {
        if (intent?.action != Intent.ACTION_SEND && intent?.action != Intent.ACTION_SEND_MULTIPLE) return
        val clip = intent.clipData
        val files = (if (clip == null) emptyList() else (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }).ifEmpty { streams(intent) }
            // never Agneta's own files, which another app could name
            .filter { it.scheme == "content" && it.authority?.startsWith(packageName) != true }.distinct()
        if (files.isEmpty()) {
            Toast.makeText(this, "Agneta can only take files that are shared to it. This was not a file.", Toast.LENGTH_LONG).show()
            return
        }
        shared = Shared(files)
        if (at.edit == null) {
            at.shown = null
            at.aside = null
            at.choosing = false
        }
        if (Vault.entries != null) show()
    }

    @Suppress("DEPRECATION")
    private fun streams(intent: Intent): List<Uri> =
        if (intent.action == Intent.ACTION_SEND) listOfNotNull(intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri)
        else intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()

    /** For a new look or size of the letters, when Android builds the screen again. */
    override fun onRetainNonConfigurationInstance(): Any {
        rememberPlace()
        editor?.rememberPlace()
        return at
    }

    override fun noVault() {
        startActivity(Intent(this, SetupActivity::class.java))
        finish()
    }

    private fun askAboutAlerts() {
        if (dialog?.isShowing != true) AskAlerts.question(this, store)?.let(::ask)
    }

    override fun cameBack() {
        askAboutAlerts()
        if (filesPage?.availabilityChanged() == true || page?.availabilityChanged() == true) show()
        page?.start()
        codes?.start()
        statusShown?.let {
            Talks.statusChanged = it
            it()
        }
    }

    /** The computers with a color for how they are, then the vault. The desktop's status bar says the same. */
    private fun showStatusLine(line: StatusLine, vault: String) {
        // by computer, with the names they have now
        val here = store.computers.filter { Talks.connected.containsKey(it.mark) }
        val busy = Talks.doing != "" && store.others.isNotEmpty()
        // the color, the words, and the same in fewer words for a narrow screen
        val (dot, computers, short) = when {
            busy -> Triple(DOT_BUSY, Talks.doing, Talks.doing)
            // a phone that connected this one keeps no line open
            store.computers.none { !it.isPhone } -> Triple(null, "", "")
            here.size == 1 -> Triple(DOT_HERE, "${here[0].name} is connected", here[0].name)
            here.size > 1 -> Triple(DOT_HERE, "${here.size} computers are connected", "${here.size} computers")
            // the small phone with the line through it says the same
            else -> Triple(DOT_AWAY, "No computer is in reach", "No computer")
        }
        line.show(dot, here.isNotEmpty() || Talks.doing != "", computers, short, vault, busy)
    }

    override fun onStop() {
        if (Talks.statusChanged === statusShown) Talks.statusChanged = null
        statusLine?.stop()
        page?.stop()
        codes?.stop()
        page?.hide()
        editor?.hide()
        keyboard.letGo()
        super.onStop()
    }

    override fun onRequestPermissionsResult(code: Int, permissions: Array<String>, results: IntArray) = keyboard.permissionsAnswered(code)

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        when {
            copies.answered(code, result, data) || importer.answered(code, result == RESULT_OK, data) -> Unit
            code == SCAN_PICTURE -> data?.data?.takeIf { result == RESULT_OK }?.let(::scanPicture)
            code == AttachedFiles.CODE -> files.chosen(result == RESULT_OK, data?.data)
            code == AttachedFiles.SAVE_CODE -> {
                val attached = at.savingFile
                at.savingFile = null
                if (attached != null && Vault.entries != null && result == RESULT_OK) data?.data?.let { files.save(attached, it) }
            }
            else -> keyboard.discoverableAnswered(code, result)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        val draft = at.edit
        when {
            Vault.entries == null -> return super.onBackPressed()
            draft != null -> return leaveEdit(draft)
            at.selectedFile != null -> at.selectedFile = null
            at.shown != null -> at.shown = null
            at.aside != null -> at.aside = null
            at.choosing -> at.choosing = false
            at.find != "" -> { at.find = ""; toTop() }
            at.part != Part.All -> { at.part = Part.All; toTop() }
            else -> return super.onBackPressed()
        }
        list = null  // the place is the one from before
        show()
    }

    override fun locked() {
        at = Reading(Vault.round)
        importer.forget()
        super.locked()
    }

    override fun show() {
        page?.stop()
        page = null
        filesPage?.close()
        filesPage = null
        codes?.stop()
        codes = null
        maker = null
        heart = null
        editor = null
        list = null
        rows = null
        updateList = null
        root.removeAllViews()
        val entries = Vault.entries
        at.shown = at.shown?.let { old -> entries?.find { it.id == old.id } }
        val entry = at.shown
        val draft = at.edit
        when {
            entries == null -> showLocked("")
            draft != null -> showEdit(draft, entries)
            entry != null && at.selectedFile != null && entry.attachments.isNotEmpty() -> showFiles(entry)
            entry != null -> { at.selectedFile = null; showEntry(entry) }
            at.aside == Aside.Trash -> showTrash()
            at.aside == Aside.Codes -> showCodes(entries)
            at.aside == Aside.Audit -> showAudit()
            at.aside == Aside.Maker -> showMaker()
            at.choosing -> showParts(entries)
            else -> showList(entries)
        }
        if (entries != null) {
            askAboutAlerts()
            WhatsNew.showOnce(this)
            if (wish != null) root.post(::grantWish)
        }
    }

    private fun toTop() {
        at.row = 0
        at.rowTop = 0
        at.rowId = null
    }

    /** By the topmost entry but the opened one, which is the likeliest to move. */
    private fun rememberPlace(opened: Entry? = null) {
        val view = list ?: return
        toTop()
        val first = view.firstVisiblePosition
        if (first == 0 && (view.getChildAt(0)?.top ?: 0) == 0) return
        for (i in 0 until view.childCount) {
            val entry = rows?.getItem(first + i) as? Entry ?: continue
            if (entry.id == opened?.id) continue
            at.row = first + i
            at.rowTop = view.getChildAt(i).top
            at.rowId = entry.id
            return
        }
    }

    private fun goToPlace(view: ListView, rows: Rows) {
        if (at.row > 0 || at.rowTop != 0) view.setSelectionFromTop(at.rowId?.let(rows::placeOf) ?: at.row, at.rowTop)
    }

    /** Vault.entries is new. Disturbs as little of the screen as it can. */
    override fun update() {
        val entries = Vault.entries ?: return
        val old = at.shown
        val entry = old?.let { entries.find { it.id == old.id } }
        when {
            at.edit != null -> Unit
            old != null && entry == null -> { dialog?.dismiss(); show() }
            old != null && entry != null && entry.isSameAs(old) && filesPage?.availabilityChanged() != true && page?.availabilityChanged() != true -> at.shown = entry
            updateList != null -> updateList?.invoke()
            maker != null -> maker?.showMade()
            else -> {
                val place = scroller()?.scrollY ?: 0
                show()
                scroller()?.let { it.post { it.scrollTo(0, place) } }
            }
        }
    }

    private fun scroller() = (0 until root.childCount).map(root::getChildAt).firstNotNullOfOrNull { it as? ScrollView }

    // the list

    private fun showList(entries: List<Entry>) {
        val top = bar()
        val rows = Rows(pieces, entries)
        val choice = pieces.label("", 15f, pieces.ink).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(44)
            setPadding(dp(16), 0, dp(12), 0)
            setCompoundDrawablesRelativeWithIntrinsicBounds(0, 0, R.drawable.ic_more, 0)
            compoundDrawableTintList = pieces.ink
            background = ripple()
            setOnClickListener {
                rememberPlace()
                at.choosing = true
                hideKeyboard()
                show()
            }
        }
        val nothing = pieces.label("", 16f, pieces.faint).apply { gravity = Gravity.CENTER; setPadding(dp(28), dp(40), dp(28), dp(40)) }
        val view = ListView(this).apply {
            adapter = rows
            divider = null
            isFastScrollEnabled = true
            setOnItemClickListener { _, _, position, _ ->
                val entry = rows.getItem(position) as? Entry ?: return@setOnItemClickListener
                shared?.let { return@setOnItemClickListener askToAddShared(it, entry) }
                rememberPlace(entry)
                at.shown = entry
                hideKeyboard()
                show()
            }
            setOnItemLongClickListener { _, _, position, _ -> (rows.getItem(position) as? Entry)?.let(::showRowMenu) != null }
        }
        val status = pieces.label("", 12f, pieces.faint).apply { gravity = Gravity.CENTER; setPadding(dp(8), dp(6), dp(8), dp(6)); isSingleLine = true }
        val line = StatusLine(status).also { statusLine?.stop(); statusLine = it }
        fun showStatus() {
            val ago = DateUtils.getRelativeTimeSpanString(Vault.receivedAt(this), System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS)
            // a nudge for what the people of a shared group do not have yet
            val everything = Vault.entries.orEmpty() + Vault.trash
            val behind = People(this).all.map { it to it.waiting(everything) }.filter { it.first.groups.isNotEmpty() && it.second > 0 }
            val vault = if (behind.isNotEmpty()) behind.first().let { (person, count) -> (if (count == 1) "1 change" else "$count changes") + " not shared with ${person.name} yet" }
                else Vault.revision + " · " + when {
                store.others.isEmpty() -> if (Vault.isSaved(this)) "copy saved" else "no copy saved yet"
                !Vault.isChanged(this) -> "synced $ago"
                store.computers.none { !it.isPhone } -> "not on the other phone yet"
                store.computers.size > 1 -> "not on a computer yet"
                else -> "not on the computer yet"
            }
            showStatusLine(line, vault)
        }
        showStatus()
        statusShown = ::showStatus
        Talks.statusChanged = statusShown
        fun search(text: String) {
            at.find = text
            rows.show(at.part, text)
            choice.text = "${at.part.title}  (${rows.found})"
            // the handle on the right stays in sight when there is much to scroll
            view.isFastScrollAlwaysVisible = text.isBlank() && rows.count > 50
            val elsewhere = at.part != Part.All
            nothing.text = if (elsewhere) "Nothing found in \"${at.part.title}\".\nTap to look everywhere." else if (Vault.entries.isNullOrEmpty()) "Nothing saved yet. Tap the plus at the top to save your first login." else "Nothing found."
            nothing.setOnClickListener(if (elsewhere) View.OnClickListener { at.part = Part.All; toTop(); show() } else null)
            nothing.isClickable = elsewhere
        }
        top.addView(EditText(this).apply {
            hint = "Search"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            imeOptions = EditorInfo.IME_ACTION_SEARCH or EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_NO
            setText(at.find)
            setSelection(at.find.length)
            addTextChangedListener(object : TextWatcher {
                override fun afterTextChanged(s: Editable) {
                    search(s.toString())
                    view.setSelection(0)
                }
                override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
                override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            })
        }, LinearLayout.LayoutParams(0, WRAP, 1f).apply { marginStart = dp(8) })
        top.addView(pieces.icon(R.drawable.ui_lock, "Lock") { Vault.lock() })
        top.addView(pieces.icon(R.drawable.ui_menu, "Menu") { showMenu(it) })
        search(at.find)
        root.addView(LinearLayout(this).apply {
            gravity = Gravity.CENTER_VERTICAL
            setPadding(0, 0, dp(4), 0)
            addView(FrameLayout(context).apply { addView(choice, FrameLayout.LayoutParams(WRAP, WRAP)) }, LinearLayout.LayoutParams(0, WRAP, 1f))
            addView(pieces.icon(R.drawable.ui_add, "New entry") { showNewMenu(it) })
        })
        val news = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(news)
        showNews(news)
        root.addView(FrameLayout(this).apply {
            addView(view, FrameLayout.LayoutParams(MATCH, MATCH))
            addView(nothing, FrameLayout.LayoutParams(MATCH, WRAP))
        }, LinearLayout.LayoutParams(MATCH, 0, 1f))
        root.addView(status, LinearLayout.LayoutParams(MATCH, WRAP))
        view.emptyView = nothing
        goToPlace(view, rows)
        list = view
        this.rows = rows
        updateList = {
            rememberPlace()
            rows.all = Vault.entries ?: emptyList()
            showStatus()
            showNews(news)
            search(at.find)
            goToPlace(view, rows)
        }
    }

    /** Over the list: another vault that waits for an answer, or that a copy should be saved. */
    private fun showNews(box: LinearLayout) {
        box.removeAllViews()
        fun add(text: String, vararg choices: Pair<String, () -> Unit>) = box.addView(LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            background = pieces.panel()
            setPadding(dp(16), dp(12), dp(8), dp(4))
            addView(pieces.label(text, 15f, pieces.ink).apply { setPadding(0, 0, dp(8), 0) })
            addView(LinearLayout(context).apply {
                gravity = Gravity.END
                for ((name, act) in choices) addView(pieces.textButton(name) { act() }, LinearLayout.LayoutParams(WRAP, WRAP))
            }, LinearLayout.LayoutParams(MATCH, WRAP))
        }, LinearLayout.LayoutParams(MATCH, WRAP).apply { setMargins(dp(12), dp(4), dp(12), dp(8)) })

        shared?.let { share ->
            val names = share.names ?: share.files.map { AttachedFiles.nameOf(this, it) }.also { share.names = it }
            val what = if (names.size == 1) "\"${names[0]}\" was shared with Agneta." else "${names.size} files were shared with Agneta: ${names.joinToString(", ")}."
            add("$what Tap an entry to add ${if (names.size == 1) "it" else "them"} there, or make a new entry.",
                "Cancel" to { shared = null; showNews(box) }, "New entry" to { newForShared(share) })
        }
        val other = Vault.offeredBy(this)
        if (other != null) add("${other.name} has a different vault from this phone. Nothing was merged or replaced.",
            "Look at it" to { startActivity(Intent(this, SetupActivity::class.java)) })
        else if (Vault.needsCopy(this)) add("Your passwords are only on this phone. Save a copy, or they are gone if the phone is lost or breaks.",
            "Later" to { Vault.remindLater(this); showNews(box) }, "Save a copy..." to { ask(copies.question()) })
    }

    private fun showMenu(button: View) = PopupMenu(this, button).run {
        if (FillSetupActivity.isPossible(this@MainActivity)) menu.add("Fill in logins").setOnMenuItemClickListener {
            startActivity(Intent(this@MainActivity, FillSetupActivity::class.java))
            true
        }
        menu.add("Type on a computer as a keyboard...").setOnMenuItemClickListener { keyboard.addComputer(); true }
        menu.add("Install Agneta on a computer...").setOnMenuItemClickListener { askSystem(); true }
        if (!BuildConfig.PLAY && store.computers.isNotEmpty()) menu.add("Check for updates").setOnMenuItemClickListener {
            startActivity(Intent(this@MainActivity, UpdateActivity::class.java))
            true
        }
        menu.add("Make a password").setOnMenuItemClickListener { openAside(Aside.Maker); true }
        menu.add("Check my passwords").setOnMenuItemClickListener { openAside(Aside.Audit); true }
        menu.add("One-time codes").setOnMenuItemClickListener { openAside(Aside.Codes); true }
        if (Vault.exists(this@MainActivity)) menu.add("Save a copy of the vault...").setOnMenuItemClickListener { ask(copies.question()); true }
        menu.add("Import from LastPass...").setOnMenuItemClickListener { importer.begin(); true }
        menu.add("Sharing").setOnMenuItemClickListener { startActivity(Intent(this@MainActivity, PeopleActivity::class.java)); true }
        menu.add("Trash").setOnMenuItemClickListener { openAside(Aside.Trash); true }
        menu.add("Settings").setOnMenuItemClickListener { startActivity(Intent(this@MainActivity, SetupActivity::class.java)); true }
        show()
    }

    private fun openAside(aside: Aside) {
        rememberPlace()
        at.aside = aside
        hideKeyboard()
        show()
    }

    private fun showTrash() {
        bar("Trash")
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(0, dp(4), 0, dp(24)) }
        root.addView(ScrollView(this).apply { addView(column) }, LinearLayout.LayoutParams(MATCH, 0, 1f))
        val trash = Vault.trash
        column.addView(pieces.label(if (trash.isEmpty()) "The trash is empty." else "Entries in the trash are deleted for good after $TRASH_DAYS days.", 15f, pieces.faint).apply { setPadding(dp(20), dp(8), dp(20), dp(12)) })
        for (entry in trash) {
            val row = LinearLayout(this).apply {
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(60)
                setPadding(dp(20), dp(6), dp(8), dp(6))
            }
            row.addView(LinearLayout(this).apply {
                orientation = LinearLayout.VERTICAL
                addView(pieces.lineLabel(16f, pieces.ink).apply { text = entry.title; typeface = Typeface.DEFAULT_BOLD })
                addView(pieces.lineLabel(14f, pieces.faint).apply { text = listOf(daysLeft(entry), entry.below).filter { it != "" }.joinToString("  -  ") })
            }, LinearLayout.LayoutParams(0, WRAP, 1f))
            row.addView(pieces.icon(R.drawable.ui_delete, "Delete ${entry.title} for good") { askToPurge(entry) })
            row.addView(pieces.textButton("Restore") { change(JSONObject().put("id", entry.id).put("trash", false)) { update() } }.apply {
                contentDescription = "Restore ${entry.title}"
            })
            column.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
        }
        // what shared groups have there goes one at a time
        if (trash.size > 1 && trash.any { it.shared == "" }) column.addView(pieces.textButton("Empty the trash...") { askToPurge(null) }, LinearLayout.LayoutParams(WRAP, WRAP).apply { topMargin = dp(12); marginStart = dp(8) })
    }

    /**
     * All of the own vault's for null. What a shared group has in the trash
     * stays then: deleted for good it is gone for everybody in the group, so
     * those go one at a time, and the question says so.
     */
    private fun askToPurge(entry: Entry?) {
        val own = Vault.trash.count { it.shared == "" }
        val ofGroups = Vault.trash.size - own
        if (entry == null && own == 0) return
        val where = if (entry != null && entry.shared != "") ", here and for everybody in its shared group." else if (store.others.isEmpty()) "." else ", here and on your other devices."
        val left = if (entry != null || ofGroups == 0) "" else
            "\n\n" + if (ofGroups == 1) "The entry of a shared group stays. Delete it by itself: it is then gone for everybody in the group."
            else "The $ofGroups entries of shared groups stay. Delete those one at a time: they are then gone for everybody in the group."
        ask(AlertDialog.Builder(this).setTitle(if (entry != null) "Delete it for good?" else if (own == 1) "Delete it for good?" else "Delete all $own for good?")
            .setMessage((if (entry != null) "\"${entry.title}\" cannot be brought back after this" else if (own == 1) "It cannot be brought back after this" else "They cannot be brought back after this") + where + left)
            .setPositiveButton("Delete for good") { _, _ -> change(JSONObject().put("id", entry?.id ?: "").put("purge", true)) { update() } }
            .setNegativeButton("Cancel", null))
    }

    private fun showCodes(entries: List<Entry>) {
        bar("One-time codes")
        codes = CodesPage(pieces, entries, ::copy).also {
            root.addView(it.view, LinearLayout.LayoutParams(MATCH, 0, 1f))
            it.start()
        }
    }

    private fun showAudit() {
        bar("Check my passwords")
        root.addView(AuditPage(pieces) { at.shown = it; show() }.view, LinearLayout.LayoutParams(MATCH, 0, 1f))
    }

    private fun showMaker() {
        bar("Make a password")
        maker = MakerPage(pieces, ::copy, ::change, { password, url ->
            edit(Draft(null, Kind.Login).also {
                it["password"] = password
                // a program is no address, but a name for a start
                it[if (webAddress(url) != null) "url" else "name"] = url
            })
        }) { entry, password -> edit(Draft(entry, entry.kind).also { it["password"] = password }) }.also { root.addView(it.view, LinearLayout.LayoutParams(MATCH, 0, 1f)) }
    }

    /** As TVault.DaysLeft counts them. */
    private fun daysLeft(entry: Entry): String {
        val deleted = runCatching { Instant.parse(entry.deleted) }.getOrNull() ?: return ""
        val days = Duration.between(Instant.now(), deleted.plus(Duration.ofDays(TRASH_DAYS))).toDays().coerceAtLeast(0)
        return when (days) {
            0L -> "goes today"
            1L -> "1 day left"
            else -> "$days days left"
        }
    }

    /** The phone types the address of the newest release into the browser there. */
    private fun askSystem() {
        val systems = arrayOf("Linux", "Windows", "Mac")
        AlertDialog.Builder(this).setTitle("Which system does the computer run?")
            .setItems(systems) { _, which ->
                AlertDialog.Builder(this).setTitle("Click in the address bar of its browser")
                    .setMessage("The phone types the address of the newest Agneta there, as a keyboard. Then press Enter on the computer, and the download starts.")
                    .setPositiveButton("Type it") { _, _ -> keyboard.type("The address", DOWNLOAD + PLATFORMS[which], other = true) }
                    .setNegativeButton("Cancel", null).show()
            }.show()
    }

    private fun showNewMenu(button: View) = PopupMenu(this, button).run {
        for (kind in Kind.entries) menu.add("New ${kind.title}").setOnMenuItemClickListener {
            edit(Draft(null, kind, (at.part as? Part.Folder)?.name ?: ""))
            editor?.startTyping()
            true
        }
        show()
    }

    /** What is wanted most of an entry, without opening it. */
    /** Into a shared group, where the people of that group get it. */
    private fun share(entry: Entry) {
        val groups = Vault.groups
        if (groups.isEmpty()) return ask(AlertDialog.Builder(this).setTitle("No shared group yet")
            .setMessage("Entries are shared by putting them in a shared group, for example Family. Make one under \"Sharing\" first.")
            .setPositiveButton("Sharing") { _, _ -> startActivity(Intent(this, PeopleActivity::class.java)) }.setNegativeButton("Cancel", null))
        // two groups may have the same name, one of them somebody else's
        val people = People(this).all
        val names = groups.map { group ->
            if (group.mine) group.name else "${group.name}, from ${people.find { it.shares(group) }?.name ?: "somebody else"}"
        }
        ask(AlertDialog.Builder(this).setTitle("Share \"${entry.title}\" in").setItems(names.toTypedArray()) { _, i ->
            // the own vault brings a group's key to every phone, but not its entries
            if (Vault.groupData(groups[i]) == null) ask(AlertDialog.Builder(this).setTitle("Not from this phone").setMessage(Vault.notHere(groups[i])).setPositiveButton("OK", null))
            else confirmShare(entry, groups[i], names[i])
        }
            .setNegativeButton("Cancel", null))
    }

    private fun confirmShare(entry: Entry, group: Group, name: String) = ask(AlertDialog.Builder(this).setTitle("Share it in \"$name\"?")
        .setMessage("Everybody in that group gets \"${entry.title}\" with the next sync, and with it the earlier passwords and other earlier values it has kept.\n\n" +
            "A shared entry is kept only on this phone and on the phones of the people in the group. It is removed from your computers and your other phones, and it is not in a saved copy of the vault.")
        .setPositiveButton("Share") { _, _ ->
            Vault.share(this, entry, group) { problem ->
                Toast.makeText(this, problem ?: "Shared in \"${group.name}\". The people in that group get it with the next sync.", Toast.LENGTH_LONG).show()
                if (problem == null) show()
            }
        }.setNegativeButton("Cancel", null))

    private fun stopSharing(entry: Entry) = ask(AlertDialog.Builder(this).setTitle("Stop sharing \"${entry.title}\"?")
        .setMessage("It goes back into your own vault. The others lose it with their next sync, but they may have seen or copied it; change its password if that matters.")
        .setPositiveButton("Stop sharing") { _, _ ->
            Vault.unshare(this, entry) { problem ->
                Toast.makeText(this, problem ?: "No longer shared. It is back in your own vault.", Toast.LENGTH_LONG).show()
                if (problem == null) show()
            }
        }.setNegativeButton("Cancel", null))

    private fun showRowMenu(entry: Entry) {
        // a newer one can come while the menu is open
        fun now() = Vault.entries?.find { it.id == entry.id } ?: entry
        val site = webAddress(entry.url).takeIf { entry.url != "" }
        val choices = buildList<Pair<String, () -> Unit>> {
            if (entry.user != "") add("Copy the user name" to { copy("User name", now().user) })
            if (entry.password != "") add("Copy the password" to { copy("Password", now().password) })
            if (entry.codeSecret != "" && Vault.codeNow(entry.codeSecret) != null)
                add("Copy the one-time code" to { Vault.codeNow(now().codeSecret)?.let { copy("One-time code", it.first) } })
            fun addCopy(field: String, what: String) = entry.more[field]?.let { add("Copy the $what" to { now().more[field]?.let { v -> copy(FIELD_NAMES.getValue(field), v) } }) }
            addCopy("cardnumber", "card number")
            addCopy("cardcode", "security code")
            addCopy("email", "email address")
            addCopy("phone", "phone number")
            if (entry.isNote && entry.notes != "") add("Copy the note" to { copy("Note", now().notes) })
            if (site != null) add("Open the website" to { browse(site) })
            if (site != null && entry.password != "") add("Copy the password and open the website" to { copy("Password", now().password); browse(site) })
            if (site != null && entry.isLogin) add("Change the password on the site" to { ChangePage.of(this@MainActivity, now().url)?.let(::browse) })
            add("Edit" to { edit(Draft(now(), entry.kind)) })
            if (entry.shared != "") add("Stop sharing" to { stopSharing(now()) }) else add("Share..." to { share(now()) })
        }
        ask(AlertDialog.Builder(this).setTitle(entry.title).setItems(choices.map { it.first }.toTypedArray()) { _, i -> choices[i].second() })
    }

    /** A page and no dialog, so that it goes with everything else when Agneta locks. */
    private fun showParts(entries: List<Entry>) {
        bar("Show")
        val column = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; setPadding(0, dp(8), 0, dp(24)) }
        root.addView(ScrollView(this).apply { addView(column) }, LinearLayout.LayoutParams(MATCH, 0, 1f))
        fun add(part: Part) {
            val count = entries.count(part::has)
            if (count == 0 && part != Part.All) return
            val row = LinearLayout(this).apply {
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(52)
                setPadding(dp(20), dp(8), dp(20), dp(8))
                background = ripple()
                setOnClickListener {
                    at.choosing = false
                    at.part = part
                    toTop()
                    show()
                }
            }
            val now = part.title == at.part.title && part.javaClass == at.part.javaClass
            row.addView(pieces.label(part.title, 17f, pieces.ink).apply { if (now) typeface = Typeface.DEFAULT_BOLD }, LinearLayout.LayoutParams(0, WRAP, 1f))
            row.addView(pieces.label("$count", 15f, pieces.faint))
            column.addView(row)
        }
        listOf(Part.All, Part.Favorites, Part.Logins, Part.Notes, Part.Cards, Part.People).forEach(::add)
        val folders = foldersOf(entries)
        if (folders.isEmpty()) return
        column.addView(pieces.label("Folders", 14f, pieces.faint).apply { typeface = Typeface.DEFAULT_BOLD; setPadding(dp(20), dp(18), dp(20), dp(4)); isAccessibilityHeading = true })
        for (folder in folders) add(Part.Folder(folder))
        add(Part.Loose)
    }

    // one entry

    private fun showFiles(entry: Entry) {
        bar("Files")
        filesPage = FilesPage(pieces, entry.attachments, at.selectedFile.orEmpty(), files, { at.selectedFile = it }) { attached ->
            if (files.choosePlace(attached)) at.savingFile = attached
        }.also { root.addView(it.view, LinearLayout.LayoutParams(MATCH, 0, 1f)) }
    }

    private fun showEntry(entry: Entry) {
        val top = bar(entry.title)
        heart = pieces.icon(R.drawable.ui_favorite, "Add to the favorites") { turnFavorite() }.also(top::addView)
        showHeart(entry)
        top.addView(pieces.icon(R.drawable.ic_edit, "Edit") { at.shown?.let { edit(Draft(it, it.kind)) } })
        page = EntryPage(pieces, entry, ::copy, keyboard::type, ::browse, { askToTrash(entry) }, files, { attached -> at.selectedFile = attached.id; show() }) { key ->
            change(JSONObject().put("id", entry.id).put("dropprogram", key)) { update() }
        }.also {
            root.addView(it.view, LinearLayout.LayoutParams(MATCH, 0, 1f))
            it.start()
        }
    }

    private fun showHeart(entry: Entry) = heart?.run {
        setImageResource(if (entry.favorite) R.drawable.ui_favorite_filled else R.drawable.ui_favorite)
        contentDescription = if (entry.favorite) "Remove from the favorites" else "Add to the favorites"
    }

    private fun turnFavorite() {
        val entry = at.shown ?: return
        change(JSONObject().put("id", entry.id).put("favorite", !entry.favorite)) {
            val now = Vault.entries?.find { it.id == entry.id }
            // the page stays as it is, with what is open on it
            if (now != null && heart != null && at.shown?.id == now.id) {
                at.shown = now
                showHeart(now)
            } else update()
        }
    }

    private fun askToTrash(entry: Entry) = ask(AlertDialog.Builder(this).setTitle("Move it to the trash?")
        .setMessage("\"${entry.title}\" goes to the trash${if (entry.shared != "") ", here now and for the people in its shared group with the next sync" else if (store.others.isEmpty()) "" else ", here now and on your other devices with the next sync"}. It can be restored from the trash within $TRASH_DAYS days.")
        .setPositiveButton("Move to the trash") { _, _ -> change(JSONObject().put("id", entry.id).put("trash", true)) { update() } }
        .setNegativeButton("Cancel", null))

    /** In the browser of this phone, also where an app would like to have the address. */
    private fun browse(address: Uri) {
        val view = Intent(Intent.ACTION_VIEW, address).addCategory(Intent.CATEGORY_BROWSABLE).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        val inBrowser = Intent(view).apply { selector = Intent(Intent.ACTION_VIEW, Uri.fromParts("http", "", null)).addCategory(Intent.CATEGORY_BROWSABLE) }
        runCatching { startActivity(inBrowser) }.recoverCatching { startActivity(view) }
            .onFailure { Toast.makeText(this, "No browser was found.", Toast.LENGTH_SHORT).show() }
    }

    // changing an entry

    private fun edit(draft: Draft) {
        rememberPlace()
        at.edit = draft
        hideKeyboard()
        show()
    }

    private fun showEdit(draft: Draft, entries: List<Entry>) {
        val top = bar(if (!draft.isNew) draft.title else "New ${draft.kind.title}")
        top.addView(pieces.textButton("Save") { save(draft) }.apply { typeface = Typeface.DEFAULT_BOLD })
        editor = EditPage(pieces, draft, foldersOf(entries), ::ask, ::choosePicture).also { root.addView(it.view, LinearLayout.LayoutParams(MATCH, 0, 1f)) }
    }

    private fun choosePicture() {
        runCatching { startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("image/*"), SCAN_PICTURE) }
            .onFailure { Toast.makeText(this, "This phone has no app to choose a picture with.", Toast.LENGTH_LONG).show() }
    }

    private fun scanPicture(where: Uri) {
        val draft = at.edit ?: return
        thread(name = "scan") {
            val result = runCatching { CodePicture.read(this, where) }
            runOnUiThread {
                if (isDestroyed || at.edit !== draft) return@runOnUiThread
                val problem = result.exceptionOrNull()?.let { it.message ?: "The picture cannot be read." } ?: when (result.getOrNull()!!.size) {
                    0 -> "No QR code was found in the picture."
                    1 -> null
                    else -> "There is more than one code in the picture. Cut out the one you want."
                }
                if (problem != null) Toast.makeText(this, problem, Toast.LENGTH_LONG).show() else editor?.putSetup(result.getOrNull()!![0])
            }
        }
    }

    private fun leaveEdit(draft: Draft) {
        if (changing) return
        if (!draft.isChanged) return closeEdit()
        ask(AlertDialog.Builder(this).setTitle("Unsaved changes").setMessage("Save the changes to this entry?")
            .setPositiveButton("Save") { _, _ -> save(draft) }
            .setNegativeButton("Throw away") { _, _ -> closeEdit() }
            .setNeutralButton("Cancel", null))
    }

    private fun closeEdit() {
        at.edit = null
        hideKeyboard()
        show()
    }

    private fun save(draft: Draft) {
        if (!draft.isNew && !draft.isChanged) return closeEdit()
        if (draft.lacksName) {
            editor?.askForName()
            return
        }
        if (draft.hasBadDate) {
            editor?.askForDate()
            return
        }
        change(draft.change()) {
            at.shown = Vault.entries?.find { it.id == draft.id }
            closeEdit()
            shared?.takeIf { it.draftId == draft.id }?.let { keepShared(it, draft.id) }
        }
    }

    // files shared with Agneta

    private fun newForShared(share: Shared) {
        val draft = Draft(null, Kind.Note, (at.part as? Part.Folder)?.name ?: "")
        draft["name"] = share.names?.firstOrNull()?.substringBeforeLast('.')?.trim()?.takeIf { it != "" && it != "file" } ?: ""
        share.draftId = draft.id
        edit(draft)
        editor?.startTyping()
    }

    private fun askToAddShared(share: Shared, entry: Entry) {
        val count = share.files.size
        ask(AlertDialog.Builder(this).setTitle("Add to \"${entry.title}\"?")
            .setMessage(if (count == 1) "The file is sealed into this entry." else "The $count files are sealed into this entry.")
            .setPositiveButton("Add") { _, _ -> keepShared(share, entry.id) }
            .setNegativeButton("Cancel", null))
    }

    /** One file after the other, each read only when it is its turn. */
    private fun keepShared(share: Shared, entryId: String) {
        if (share.busy) return
        share.busy = true
        Toast.makeText(this, "Sealing into the vault...", Toast.LENGTH_SHORT).show()
        val problems = mutableListOf<String>()
        var kept = 0
        fun next(i: Int) {
            if (i < share.files.size) thread(name = "share") {
                val read = runCatching { AttachedFiles.read(this, share.files[i]) }
                runOnUiThread {
                    read.onFailure {
                        problems += "${share.names?.getOrNull(i) ?: "A file"}: ${it.message ?: "it could not be read."}"
                        next(i + 1)
                    }
                    read.onSuccess { (name, data) ->
                        Vault.attach(this, entryId, name, data) { problem ->
                            data.fill(0)
                            if (problem != null) problems += "$name: $problem" else kept++
                            next(i + 1)
                        }
                    }
                }
            } else keptShared(share, entryId, kept, problems)
        }
        next(0)
    }

    private fun keptShared(share: Shared, entryId: String, kept: Int, problems: List<String>) {
        if (shared === share) shared = null
        if (isDestroyed || Vault.entries == null) return
        if (kept > 0 && at.edit == null) {
            at.aside = null
            at.choosing = false
            at.shown = Vault.entries?.find { it.id == entryId }
        }
        show()
        val them = if (kept == 1) "it" else "them"
        val message = buildString {
            if (kept > 0) {
                append(if (kept == 1) "The file is" else "$kept files are")
                append(" sealed in the vault now")
                append(if (store.others.isEmpty()) "." else ", and ${if (kept == 1) "goes" else "go"} to your other devices with the next sync.")
                append(" The original${if (kept == 1) " is" else "s are"} still where you shared $them from, and perhaps in a backup online too. Delete $them there if ${if (kept == 1) "it" else "they"} should be in Agneta only.")
            }
            if (problems.isNotEmpty()) append((if (kept > 0) "\n\n" else "") + "Not kept:\n" + problems.joinToString("\n"))
        }
        ask(AlertDialog.Builder(this).setTitle(if (kept > 0) "Kept in Agneta" else "Nothing was kept").setMessage(message).setPositiveButton("OK", null))
    }

    /** done is called when it is saved and the vault still open. */
    private fun change(change: JSONObject, done: () -> Unit) {
        if (changing) return
        changing = true
        val round = Vault.round
        Vault.change(this, change) { problem ->
            changing = false
            if (problem != null) Toast.makeText(this, "The change was not saved. $problem", Toast.LENGTH_LONG).show()
            else if (round == Vault.round) {
                done()
                // the page was built again meanwhile, for a new look or size of the letters
                if (isDestroyed) Vault.onOpen.toList().forEach { it() }
            }
        }
    }

    private fun copy(name: String, value: String) {
        val clipboard = getSystemService(ClipboardManager::class.java)
        val clip = ClipData.newPlainText("Agneta", value)
        // the preview and the keyboard's history leave it out
        clip.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
        clipboard.setPrimaryClip(clip)
        val seconds = Choices.clipSeconds(this)
        Talks.main.removeCallbacksAndMessages(CLEAR)
        Talks.main.postDelayed({
            // out of sight the app is not told what is there, and clears it anyway
            val there = clipboard.primaryClipDescription?.label
            if (there == null || there == "Agneta") clipboard.clearPrimaryClip()
        }, CLEAR, seconds * 1000L)
        Toast.makeText(this, "$name copied for ${Choices.seconds(seconds)}", Toast.LENGTH_SHORT).show()
    }

    /** Files shared with Agneta from another app, until they are in an entry. */
    private class Shared(val files: List<Uri>) {
        var names: List<String>? = null
        /** The new entry they go to when it is saved. */
        var draftId: String? = null
        var busy = false
    }

    companion object {
        // across a new look, and a lock: only where the files are
        private var shared: Shared? = null
        // the same as the dots in the desktop's status bar
        val DOT_HERE = Color.rgb(58, 154, 79)
        val DOT_BUSY = Color.rgb(46, 138, 208)
        val DOT_AWAY = Color.rgb(154, 154, 154)
        // TrashDays in vaultstore.pas
        const val TRASH_DAYS = 30L
        // Keyboard has 41, CopySaver 42 and Importer 46
        const val SCAN_PICTURE = 45
        /** In the intent from the settings: what to open once the vault is. */
        const val GO = "go"
        const val GO_KEYBOARD = "keyboard"
        const val GO_SHARING = "sharing"
        // Houston downloads the newest release for the platform named
        const val DOWNLOAD = "https://tonystone.us/cgi-bin/agneta/houston.cgi?latest="
        val PLATFORMS = arrayOf("linux-x86_64", "windows-x86_64", "darwin-aarch64")
        val CLEAR = Any()
    }
}
