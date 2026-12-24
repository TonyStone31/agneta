package us.tonystone.agneta

import android.content.res.ColorStateList
import android.text.TextUtils
import android.widget.TextView

/**
 * The line at the bottom: the computers, then the vault, always the same
 * text. When both do not fit, the computers are said in fewer words, and
 * when that is still too long only one of the two is shown. A small phone
 * stays at the left all the time: filled while a computer is connected, else
 * an outline with a line through it.
 */
class StatusLine(private val view: TextView) {
    private var computers = ""
    private var short = ""
    private var vault = ""
    private var busy = false
    private val again = Runnable { draw() }

    init {
        view.ellipsize = TextUtils.TruncateAt.END
    }

    /**
     * No color without a computer, and no small phone then. short says the
     * same as computers in fewer words. While something goes over the air
     * that is what stays when there is room for one part only, else the vault.
     */
    fun show(color: Int?, isConnected: Boolean, computers: String, short: String, vault: String, busy: Boolean) {
        val picture = if (color == null) 0 else if (isConnected) R.drawable.ic_phone_on else R.drawable.ic_phone_off
        view.setCompoundDrawablesRelativeWithIntrinsicBounds(picture, 0, 0, 0)
        view.compoundDrawableTintList = color?.let(ColorStateList::valueOf)
        this.computers = computers
        this.short = short
        this.vault = vault
        this.busy = busy
        draw()
    }

    fun stop() = view.removeCallbacks(again)

    private fun draw() {
        view.removeCallbacks(again)
        val room = view.width - view.compoundPaddingLeft - view.compoundPaddingRight
        fun both(first: String) = if (first == "") vault else "$first   ·   $vault"
        fun fits(text: String) = view.paint.measureText(text) <= room
        val whole = both(computers)
        if (room <= 0) {
            // not laid out yet
            view.text = whole
            view.post(again)
            return
        }
        view.text = when {
            fits(whole) -> whole
            fits(both(short)) -> both(short)
            busy && computers != "" -> computers
            else -> vault
        }
    }
}
