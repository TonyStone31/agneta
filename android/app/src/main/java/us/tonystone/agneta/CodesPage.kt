package us.tonystone.agneta

import android.graphics.Typeface
import android.view.Gravity
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** The one-time codes of every entry, as the desktop's page of them has them. A tap copies one. */
class CodesPage(private val pieces: Pieces, entries: List<Entry>, private val copy: (String, String) -> Unit) {
    private val column = LinearLayout(pieces.activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(0, pieces.dp(4), 0, pieces.dp(24))
    }
    val view = ScrollView(pieces.activity).apply { addView(column) }
    private val shown = mutableListOf<Triple<String, TextView, HourglassView>>()
    private val tick = object : Runnable {
        override fun run() {
            for ((secret, text, glass) in shown) {
                val (code, _, period) = Vault.codeNow(secret) ?: continue
                text.text = code.chunked(3).joinToString(" ")
                glass.run(period)
            }
            Talks.main.postDelayed(this, 1000)
        }
    }

    init {
        val withCodes = entries.filter { it.codeSecret != "" && Vault.codeNow(it.codeSecret) != null }.sortedBy { it.title.lowercase() }
        column.addView(pieces.label(if (withCodes.isEmpty()) "No entry has a one-time code yet. When a site shows a QR code for an authenticator app, take a screenshot of it. Then edit the login here and choose the picture beside the setup key."
            else "Tap a code to copy it.", 15f, pieces.faint).apply { setPadding(pieces.dp(20), pieces.dp(8), pieces.dp(20), pieces.dp(12)) })
        for (entry in withCodes) row(entry)
    }

    private fun row(entry: Entry) {
        val dp = pieces::dp
        val row = LinearLayout(pieces.activity).apply {
            gravity = Gravity.CENTER_VERTICAL
            minimumHeight = dp(64)
            setPadding(dp(20), dp(6), dp(8), dp(6))
            background = pieces.activity.obtainStyledAttributes(intArrayOf(android.R.attr.selectableItemBackground)).let { a -> a.getDrawable(0).also { a.recycle() } }
            setOnClickListener { Vault.codeNow(entry.codeSecret)?.let { copy("One-time code", it.first) } }
        }
        row.addView(LinearLayout(pieces.activity).apply {
            orientation = LinearLayout.VERTICAL
            addView(pieces.lineLabel(16f, pieces.ink).apply { text = entry.title; typeface = Typeface.DEFAULT_BOLD })
            if (entry.user != "") addView(pieces.lineLabel(14f, pieces.faint).apply { text = entry.user })
        }, LinearLayout.LayoutParams(0, WRAP, 1f))
        val code = pieces.label("", 22f, pieces.ink).apply { typeface = Typeface.DEFAULT_BOLD }
        row.addView(code)
        val glass = HourglassView(pieces)
        row.addView(glass, LinearLayout.LayoutParams(dp(72), dp(48)))
        shown += Triple(entry.codeSecret, code, glass)
        column.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
    }

    /** The app is in sight. */
    fun start() {
        stop()
        tick.run()
    }

    fun stop() = Talks.main.removeCallbacks(tick)
}
