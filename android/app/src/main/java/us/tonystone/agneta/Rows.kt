package us.tonystone.agneta

import android.graphics.Color
import android.graphics.Typeface
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.BaseAdapter
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.SectionIndexer
import android.widget.TextView

/** The part of the vault the list shows. */
sealed class Part(val title: String) {
    abstract fun has(entry: Entry): Boolean

    data object All : Part("All entries") { override fun has(entry: Entry) = true }
    data object Favorites : Part("Favorites") { override fun has(entry: Entry) = entry.favorite }
    data object Logins : Part("Logins") { override fun has(entry: Entry) = entry.isLogin }
    data object Notes : Part("Notes") { override fun has(entry: Entry) = entry.isNote }
    data object Cards : Part("Bank cards") { override fun has(entry: Entry) = entry.kind == Kind.Card }
    data object People : Part("People") { override fun has(entry: Entry) = entry.kind == Kind.Person }
    data object Loose : Part("Without a folder") { override fun has(entry: Entry) = entry.group == "" }

    /** With the folders in it, which LastPass puts behind a backslash. */
    class Folder(val name: String) : Part(name) {
        override fun has(entry: Entry) = entry.group == name || entry.group.startsWith("$name\\")
    }
}

/**
 * The rows of the list: favorites, then the rest under its letters, which the
 * quick scroller shows too. Hits of a search have no headings; those with the
 * words in their name come first.
 */
class Rows(private val pieces: Pieces, var all: List<Entry>) : BaseAdapter(), SectionIndexer {
    private var rows = emptyList<Any>()          // an Entry, or the text of a heading
    private var heads = emptyList<Int>()
    private var letters = emptyArray<String>()
    var found = 0
        private set

    fun show(part: Part, text: String) {
        val words = text.lowercase().split(' ').filter { it != "" }
        val hits = all.filter { part.has(it) && it.matches(words) }
        found = hits.size
        rows = if (words.isEmpty()) withHeadings(hits, part) else hits.sortedBy { it.rank(words) }
        heads = rows.indices.filter { rows[it] is String }
        letters = heads.map { rows[it] as String }.map { if (it == FAVORITES) "♥" else it }.toTypedArray()
        notifyDataSetChanged()
    }

    private fun withHeadings(hits: List<Entry>, part: Part) = buildList {
        var last = ""
        for (entry in hits) {
            val head = if (entry.favorite && part != Part.Favorites) FAVORITES else entry.letter
            if (head != last) add(head)
            last = head
            add(entry)
        }
    }

    /** Where the entry stands now, or null. */
    fun placeOf(id: String): Int? = rows.indexOfFirst { (it as? Entry)?.id == id }.takeIf { it >= 0 }

    override fun getCount() = rows.size
    override fun getItem(position: Int) = rows[position]
    override fun getItemId(position: Int) = position.toLong()
    override fun getViewTypeCount() = 2
    override fun getItemViewType(position: Int) = if (rows[position] is String) 1 else 0
    override fun areAllItemsEnabled() = false
    override fun isEnabled(position: Int) = rows[position] is Entry

    override fun getSections(): Array<String> = letters
    override fun getPositionForSection(section: Int) = heads.getOrElse(section) { 0 }
    override fun getSectionForPosition(position: Int) = heads.indexOfLast { it <= position }.coerceAtLeast(0)

    override fun getView(position: Int, old: View?, parent: ViewGroup): View {
        val entry = rows[position] as? Entry ?: return (old as? TextView ?: heading()).apply { text = rows[position] as String }
        val row = old as? LinearLayout ?: row()
        (row.getChildAt(0) as ImageView).apply {
            val icon = entry.icon
            // a site's icon keeps its colors
            imageTintList = if (icon == null) pieces.ink else null
            // many are made for a white page, some of them black on nothing
            background = if (icon != null && pieces.isDark) pieces.plate() else null
            if (icon != null) setImageBitmap(icon) else setImageResource(entry.kind.icon)
        }
        val texts = row.getChildAt(1) as LinearLayout
        (texts.getChildAt(0) as TextView).text = entry.title
        (texts.getChildAt(1) as TextView).text = listOf(entry.below, entry.group).filter { it != "" }.joinToString("  -  ")
        texts.getChildAt(1).visibility = if (entry.below != "" || entry.group != "") View.VISIBLE else View.GONE
        row.getChildAt(2).visibility = if (entry.favorite) View.VISIBLE else View.GONE
        row.setBackgroundColor(if (position % 2 == 0) Color.TRANSPARENT else STRIPE)
        return row
    }

    private fun heading() = pieces.label("", 14f, pieces.faint).apply {
        typeface = Typeface.DEFAULT_BOLD
        setPadding(pieces.dp(16), pieces.dp(14), pieces.dp(16), pieces.dp(4))
        isAccessibilityHeading = true
    }

    private fun row() = LinearLayout(pieces.activity).apply {
        val dp = pieces::dp
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(60)
        setPadding(dp(16), dp(8), dp(16), dp(8))
        addView(pieces.picture(R.drawable.ui_login), LinearLayout.LayoutParams(dp(28), dp(28)))
        addView(LinearLayout(pieces.activity).apply {
            orientation = LinearLayout.VERTICAL
            addView(pieces.lineLabel(16f, pieces.ink).apply { typeface = Typeface.DEFAULT_BOLD })
            addView(pieces.lineLabel(14f, pieces.faint))
        }, LinearLayout.LayoutParams(0, WRAP, 1f).apply { marginStart = dp(16) })
        addView(pieces.picture(R.drawable.ui_favorite_filled), LinearLayout.LayoutParams(dp(20), dp(20)).apply { marginStart = dp(8) })
    }

    private companion object {
        const val FAVORITES = "Favorites"
        val STRIPE = Color.argb(14, 128, 128, 128)
    }
}
