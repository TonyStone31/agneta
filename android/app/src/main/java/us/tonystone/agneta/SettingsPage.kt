package us.tonystone.agneta

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.view.Gravity
import android.view.View
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** A page of settings: groups of rows on cards, under a title with the bird. */
class SettingsPage(private val activity: Activity, title: String, back: (() -> Unit)?) {
    private val pieces = Pieces(activity)
    private fun dp(n: Int) = pieces.dp(n)

    private val accent = color(android.R.attr.colorAccent)
    private val danger = ColorStateList.valueOf(if (pieces.isDark) Color.rgb(239, 83, 80) else Color.rgb(198, 40, 40))
    private val good = Color.rgb(46, 160, 67)
    private val divider = Color.argb(40, 128, 128, 128)

    private fun color(attribute: Int): ColorStateList =
        activity.obtainStyledAttributes(intArrayOf(attribute)).let { a -> a.getColorStateList(0)!!.also { a.recycle() } }

    private val column = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(dp(16), dp(8), dp(16), dp(32))
    }
    val view: View = ScrollView(activity).apply {
        fitsSystemWindows = true
        addView(column)
    }
    private var card: LinearLayout? = null

    init {
        column.addView(LinearLayout(activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(64)
            if (back != null) addView(pieces.icon(R.drawable.ui_back, "Back") { back() })
            else addView(ImageView(activity).apply { setImageResource(R.mipmap.ic_launcher) }, LinearLayout.LayoutParams(dp(40), dp(40)).apply { marginStart = dp(4) })
            addView(pieces.label(title, 24f, pieces.ink).apply { typeface = Typeface.DEFAULT_BOLD }, LinearLayout.LayoutParams(0, WRAP, 1f).apply { marginStart = dp(12) })
        }, LinearLayout.LayoutParams(MATCH, WRAP))
    }

    /** A note over everything, for what just happened. */
    fun notice(text: String) {
        card = null
        column.addView(pieces.label(text, 15f, pieces.ink).apply {
            background = GradientDrawable().apply { setColor(Color.argb(40, Color.red(accent.defaultColor), Color.green(accent.defaultColor), Color.blue(accent.defaultColor))); cornerRadius = dp(12).toFloat() }
            setPadding(dp(16), dp(14), dp(16), dp(14))
        }, LinearLayout.LayoutParams(MATCH, WRAP).apply { topMargin = dp(8) })
    }

    /** The heading of a group; the rows after it go on one card. Without a heading the card stands apart by its distance. */
    fun section(heading: String) {
        if (heading != "") column.addView(pieces.label(heading, 14f, accent).apply { typeface = Typeface.DEFAULT_BOLD; setPadding(dp(16), 0, dp(16), 0) },
            LinearLayout.LayoutParams(MATCH, WRAP).apply { topMargin = dp(24); bottomMargin = dp(8) })
        card = LinearLayout(activity).apply {
            orientation = LinearLayout.VERTICAL
            background = pieces.panel()
            clipToOutline = true
        }.also { column.addView(it, LinearLayout.LayoutParams(MATCH, WRAP).apply { if (heading == "") topMargin = dp(32) }) }
    }

    /** Small print under a card. */
    fun footnote(text: String) {
        card = null
        column.addView(pieces.label(text, 14f, pieces.faint).apply { setPadding(dp(16), 0, dp(16), 0) },
            LinearLayout.LayoutParams(MATCH, WRAP).apply { topMargin = dp(8) })
    }

    enum class Look { Plain, Action, Danger }

    /**
     * One row: an icon, a title, a line under it, and what a tap does. [dot]
     * colors the icon green when true and gray when false, [more] adds a button for its menu.
     */
    fun row(title: String, detail: String = "", look: Look = Look.Plain, icon: Int = 0, dot: Boolean? = null,
            more: ((View) -> Unit)? = null, click: ((View) -> Unit)? = null): View {
        val holder = card ?: run { section(""); card!! }
        if (holder.childCount > 0) holder.addView(View(activity).apply { setBackgroundColor(divider) },
            LinearLayout.LayoutParams(MATCH, 1).apply { marginStart = dp(16) })
        val tint = when (look) { Look.Plain -> pieces.ink; Look.Action -> accent; Look.Danger -> danger }
        val line = LinearLayout(activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(64)
            setPadding(dp(16), dp(10), if (more != null) dp(4) else dp(16), dp(10))
            // every row keeps the place of the icon, so the titles line up
            addView(ImageView(activity).apply {
                if (icon != 0) setImageResource(icon)
                imageTintList = when (dot) { true -> ColorStateList.valueOf(good); false -> pieces.faint; null -> tint }
            }, LinearLayout.LayoutParams(dp(24), dp(24)).apply { marginEnd = dp(20) })
            addView(LinearLayout(activity).apply {
                orientation = LinearLayout.VERTICAL
                addView(pieces.label(title, 17f, tint).apply { if (look != Look.Plain) typeface = Typeface.create("sans-serif-medium", Typeface.NORMAL) })
                if (detail != "") addView(pieces.label(detail, 14f, pieces.faint), LinearLayout.LayoutParams(MATCH, WRAP).apply { topMargin = dp(2) })
            }, LinearLayout.LayoutParams(0, WRAP, 1f))
            if (more != null) addView(pieces.icon(R.drawable.ic_dots, "More for $title", more))
            if (click != null) {
                isClickable = true
                isFocusable = true
                foreground = activity.obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackground)).let { a -> a.getDrawable(0).also { a.recycle() } }
                setOnClickListener(click)
            }
        }
        holder.addView(line, LinearLayout.LayoutParams(MATCH, WRAP))
        return line
    }
}
