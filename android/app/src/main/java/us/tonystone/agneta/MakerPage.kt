package us.tonystone.agneta

import android.graphics.Typeface
import android.view.Gravity
import android.view.View
import android.widget.LinearLayout
import android.widget.PopupMenu
import android.widget.ScrollView
import org.json.JSONObject
import java.time.Instant

/**
 * A new password without an entry, and the ones that were made before. One is
 * kept in the vault before it is used anywhere, so it cannot get lost.
 */
class MakerPage(private val pieces: Pieces, private val copy: (String, String) -> Unit, private val change: (JSONObject, () -> Unit) -> Unit,
                private val toNewLogin: (password: String, url: String) -> Unit, private val toLogin: (Entry, String) -> Unit) {
    private val column = LinearLayout(pieces.activity).apply { orientation = LinearLayout.VERTICAL; setPadding(pieces.dp(16), pieces.dp(8), pieces.dp(16), pieces.dp(24)) }
    private val list = LinearLayout(pieces.activity).apply { orientation = LinearLayout.VERTICAL }
    val view: View = ScrollView(pieces.activity).apply { addView(column) }

    init {
        val panel = GeneratorPanel(pieces)
        panel.button("Copy") {
            val password = panel.password
            if (password != "") change(JSONObject().put("made", password)) {
                copy("Password", password)
                showMade()
            }
        }
        panel.button("Save as a new login...") { if (panel.password != "") toNewLogin(panel.password, "") }
        column.addView(panel.view, LinearLayout.LayoutParams(MATCH, WRAP))
        column.addView(list, LinearLayout.LayoutParams(MATCH, WRAP))
        showMade()
    }

    /** Also after something came from a computer. */
    fun showMade() {
        list.removeAllViews()
        val made = Vault.made
        if (made.isEmpty()) return
        list.addView(pieces.label("Made before", 14f, pieces.faint).apply { typeface = Typeface.DEFAULT_BOLD; setPadding(pieces.dp(4), pieces.dp(18), 0, pieces.dp(4)); isAccessibilityHeading = true })
        for (one in made) list.addView(row(one))
    }

    private fun row(one: Made): View {
        val site = webAddress(one.site)?.host?.removePrefix("www.") ?: one.site
        val home = Vault.entries?.find { it.password == one.password }
        val day = runCatching { MasterActivity.dayOf(Instant.parse(one.time)) }.getOrDefault("")
        return LinearLayout(pieces.activity).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = pieces.dp(60)
            setPadding(pieces.dp(4), pieces.dp(6), pieces.dp(4), pieces.dp(6))
            background = pieces.activity.obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackground)).let { a -> a.getDrawable(0).also { a.recycle() } }
            addView(pieces.lineLabel(16f, pieces.ink).apply { text = one.password; typeface = Typeface.MONOSPACE })
            addView(pieces.lineLabel(14f, pieces.faint).apply { text = listOf(site, day, if (home != null) "in ${home.title}" else "in no login").filter { it != "" }.joinToString("  -  ") })
            setOnClickListener { showMenu(it, one, site, home) }
        }
    }

    private fun showMenu(anchor: View, one: Made, site: String, home: Entry?) = PopupMenu(pieces.activity, anchor).run {
        menu.add("Copy").setOnMenuItemClickListener { copy("Password", one.password); true }
        if (home == null) {
            menu.add("Save as a new login...").setOnMenuItemClickListener { toNewLogin(one.password, one.site); true }
            if (site != "") Vault.entries.orEmpty().filter { it.isLogin && Vault.siteScore(one.site, it.url) > 0 }.forEach { entry ->
                menu.add("Put it into ${entry.title}  (${entry.user})...").setOnMenuItemClickListener { toLogin(entry, one.password); true }
            }
        }
        menu.add("Remove from this list").setOnMenuItemClickListener { change(JSONObject().put("dropmade", one.password)) { showMade() }; true }
        show()
    }
}
