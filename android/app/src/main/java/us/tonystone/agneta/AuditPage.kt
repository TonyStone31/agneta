package us.tonystone.agneta

import android.graphics.Typeface
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import android.widget.PopupMenu
import android.widget.ScrollView

/** The passwords that deserve a change. Nothing leaves the phone for it. */
class AuditPage(private val pieces: Pieces, private val open: (Entry) -> Unit) {
    private val column = LinearLayout(pieces.activity).apply { orientation = LinearLayout.VERTICAL; setPadding(0, pieces.dp(4), 0, pieces.dp(24)) }
    val view: View = ScrollView(pieces.activity).apply { addView(column) }

    init {
        look()
    }

    private fun look() {
        column.removeAllViews()
        val says = pieces.label("Looking at the passwords...", 15f, pieces.faint).apply {
            setPadding(pieces.dp(20), pieces.dp(8), pieces.dp(20), pieces.dp(4))
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        column.addView(says)
        val years = Choices.auditYears(pieces.activity)
        Vault.audit(pieces.activity, years * 365) { found, problem ->
            if (found == null) {
                says.text = problem
                return@audit
            }
            val entries = Vault.entries ?: return@audit
            val rows = found.mapNotNull { (id, what) -> entries.find { it.id == id }?.let { it to what } }
            says.text = if (rows.isEmpty()) "No password needs attention."
                else (if (rows.size == 1) "One password deserves a change." else "${rows.size} passwords deserve a change, the most pressing first.") +
                    if (rows.any { "age unknown" in it.second }) " Imported passwords have no known age." else ""
            column.addView(pieces.textButton(old(years)) { choose(it) }, LinearLayout.LayoutParams(WRAP, WRAP).apply { marginStart = pieces.dp(8) })
            rows.forEach { (entry, what) -> row(entry, what) }
        }
    }

    private fun old(years: Int) = if (years == 0) "Never too old" else "Old after ${if (years == 1) "1 year" else "$years years"}"

    private fun choose(anchor: View) = PopupMenu(pieces.activity, anchor).run {
        for (years in Choices.AUDIT_YEARS) menu.add(old(years)).setOnMenuItemClickListener { Choices.setAuditYears(pieces.activity, years); look(); true }
        show()
    }

    private fun row(entry: Entry, what: String) = column.addView(LinearLayout(pieces.activity).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = pieces.dp(60)
        setPadding(pieces.dp(20), pieces.dp(6), pieces.dp(20), pieces.dp(6))
        background = pieces.activity.obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackground)).let { a -> a.getDrawable(0).also { a.recycle() } }
        addView(pieces.lineLabel(16f, pieces.ink).apply { text = entry.title; typeface = Typeface.DEFAULT_BOLD })
        addView(pieces.label(listOf(what, entry.user).filter { it != "" }.joinToString("  -  "), 14f, pieces.faint))
        setOnClickListener { open(entry) }
    }, LinearLayout.LayoutParams(MATCH, WRAP))
}
