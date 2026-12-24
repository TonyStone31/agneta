package us.tonystone.agneta

import android.app.Activity
import android.graphics.Typeface
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** One column of text and buttons under the bird. */
class Screen(private val activity: Activity) {
    private val column = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        setPadding(dp(28), dp(48), dp(28), dp(28))
    }
    private val scroller = ScrollView(activity).apply {
        isFillViewport = true
        addView(column)
    }
    /** Around the scroller, which would count the place of the keyboard as its own. */
    val view: View = FrameLayout(activity).apply {
        fitsSystemWindows = true
        addView(scroller)
    }

    private val primary = activity.obtainStyledAttributes(intArrayOf(android.R.attr.textColorPrimary)).let { a ->
        a.getColorStateList(0).also { a.recycle() }
    }

    init {
        clear()
    }

    private fun dp(n: Int) = (n * activity.resources.displayMetrics.density).toInt()

    private fun add(v: View, width: Int = LinearLayout.LayoutParams.MATCH_PARENT, top: Int = 16) =
        column.addView(v, LinearLayout.LayoutParams(width, LinearLayout.LayoutParams.WRAP_CONTENT).apply { topMargin = dp(top) })

    fun clear() {
        column.removeAllViews()
        scroller.scrollTo(0, 0)
        add(ImageView(activity).apply { setImageResource(R.mipmap.ic_launcher); adjustViewBounds = true }, dp(96))
    }

    private fun label(text: String, size: Float, bold: Boolean) = TextView(activity).apply {
        this.text = text
        textSize = size
        gravity = Gravity.CENTER
        setTextColor(primary)
        if (bold) typeface = Typeface.DEFAULT_BOLD
    }

    fun title(text: String) = add(label(text, 24f, true), top = 24)
    fun text(text: String) = add(label(text, 16f, false))
    fun step(text: String) = add(label(text, 18f, true), top = 28)
    fun number(text: String) = add(label(text, 44f, true).apply { letterSpacing = 0.1f }, top = 24)
    fun view(v: View) = add(v)
    fun button(text: String, click: () -> Unit) = add(Button(activity).apply { this.text = text; isAllCaps = false; textSize = 17f; setOnClickListener { click() } }, top = 20)

    /**
     * The answers go and what was asked stays, with a line about what comes
     * next: a number that the other device still shows has to be there to compare.
     */
    fun answered(next: String, cancel: () -> Unit) {
        for (i in column.childCount - 1 downTo 0) if (column.getChildAt(i) is Button) column.removeViewAt(i)
        text(next)
        button("Cancel", cancel)
    }

    /** Small ones side by side, for one thing on a list. */
    fun buttons(vararg pairs: Pair<String, () -> Unit>) = add(LinearLayout(activity).apply {
        gravity = Gravity.CENTER_HORIZONTAL
        for ((text, click) in pairs)
            addView(Button(activity, null, android.R.attr.borderlessButtonStyle).apply {
                this.text = text; isAllCaps = false; textSize = 16f; setOnClickListener { click() }
            })
    }, top = 0)
}
