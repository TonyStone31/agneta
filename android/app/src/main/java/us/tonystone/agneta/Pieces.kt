package us.tonystone.agneta

import android.app.Activity
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.text.TextUtils
import android.view.View
import android.widget.Button
import android.widget.ImageButton
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView

const val MATCH = LinearLayout.LayoutParams.MATCH_PARENT
const val WRAP = LinearLayout.LayoutParams.WRAP_CONTENT
/** After a second no Android does not ask again, so the words say where the permission is given. */
const val ALLOW_IT = "Allow it in Android's settings, under Apps, Agneta, Permissions."

/** What the pages with the passwords are put together from. */
class Pieces(val activity: Activity) {
    val ink = themeColor(android.R.attr.textColorPrimary)
    val faint = themeColor(android.R.attr.textColorSecondary)

    /** For what went wrong, readable on both grounds. */
    val alarm: Int get() = if (isDark) Color.rgb(239, 83, 80) else Color.rgb(198, 40, 40)

    val isDark = activity.resources.configuration.isNightModeActive

    /** Goes behind a site's icon in the dark. */
    fun plate() = GradientDrawable().apply { setColor(Color.rgb(228, 228, 228)); cornerRadius = dp(6).toFloat() }

    /** Sets a part off from the rest of the page. */
    fun panel() = GradientDrawable().apply { setColor(Color.argb(28, 128, 128, 128)); cornerRadius = dp(12).toFloat() }

    /** A group of related fields or actions. */
    fun card(heading: String) = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        background = panel()
        setPadding(dp(8), dp(8), dp(8), dp(8))
        addView(label(heading, 13f, faint).apply {
            isAccessibilityHeading = true
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            setPadding(0, 0, 0, dp(4))
        }, LinearLayout.LayoutParams(MATCH, WRAP))
        layoutParams = LinearLayout.LayoutParams(MATCH, WRAP).apply { bottomMargin = dp(12) }
    }

    private fun themeColor(attribute: Int): ColorStateList =
        activity.obtainStyledAttributes(intArrayOf(attribute)).let { a -> a.getColorStateList(0)!!.also { a.recycle() } }

    fun dp(n: Int) = (n * activity.resources.displayMetrics.density).toInt()

    fun label(text: String, size: Float, color: ColorStateList) = TextView(activity).apply { this.text = text; textSize = size; setTextColor(color) }

    fun lineLabel(size: Float, color: ColorStateList) = label("", size, color).apply { isSingleLine = true; ellipsize = TextUtils.TruncateAt.END }

    fun picture(resource: Int) = ImageView(activity).apply { setImageResource(resource); imageTintList = ink }

    fun textButton(text: String, click: (View) -> Unit) = Button(activity, null, android.R.attr.borderlessButtonStyle).apply {
        this.text = text
        isAllCaps = false
        textSize = 16f
        minimumHeight = dp(48)
        setOnClickListener(click)
    }

    fun icon(resource: Int, name: String, click: (View) -> Unit) = ImageButton(activity, null, android.R.attr.borderlessButtonStyle).apply {
        setImageResource(resource)
        imageTintList = ink
        contentDescription = name
        scaleType = ImageView.ScaleType.CENTER
        setOnClickListener(click)
        layoutParams = LinearLayout.LayoutParams(dp(48), dp(48))
    }
}
