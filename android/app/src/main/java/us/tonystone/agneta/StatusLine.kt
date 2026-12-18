package us.tonystone.agneta

import android.os.SystemClock
import android.content.res.ColorStateList
import android.widget.TextView

/**
 * The line at the bottom: the computers, then the vault. When both do not fit,
 * they take turns, and the letters flip over to dots and back as one gives way
 * to the other. A small phone stays at the left all the time: filled while a
 * computer is connected, else an outline with a line through it. statusline.pas
 * does the same on the computer.
 */
class StatusLine(private val view: TextView) {
    private var computers = ""
    private var vault = ""
    private var at = 0
    private var since = 0L
    private var flipFrom = ""
    private var flipStart = 0L
    private val tick = Runnable { draw() }

    /** No color without a computer, and no small phone then. */
    fun show(color: Int?, isConnected: Boolean, computers: String, vault: String) {
        val picture = if (color == null) 0 else if (isConnected) R.drawable.ic_phone_on else R.drawable.ic_phone_off
        view.setCompoundDrawablesRelativeWithIntrinsicBounds(picture, 0, 0, 0)
        view.compoundDrawableTintList = color?.let(ColorStateList::valueOf)
        this.computers = computers
        this.vault = vault
        draw()
    }

    fun stop() = view.removeCallbacks(tick)

    private fun part(index: Int) = if (index == 0) computers else vault

    private fun draw() {
        view.removeCallbacks(tick)
        val room = view.width - view.compoundPaddingLeft - view.compoundPaddingRight
        val whole = if (computers == "") vault else "$computers   ·   $vault"
        val turns = computers != "" && room > 0 && view.paint.measureText(whole) > room
        if (!turns) {
            at = 0
            flipStart = 0
            view.text = whole
            if (room <= 0) view.post(tick)  // not laid out yet
            return
        }
        val now = SystemClock.uptimeMillis()
        if (flipStart == 0L && now - since >= TURN) {
            flipFrom = part(at)
            at = 1 - at
            since = now
            flipStart = now
        }
        var shown = part(at)
        if (flipStart > 0) {
            val progress = (now - flipStart).toDouble() / FLIP
            if (progress >= 1) flipStart = 0 else shown = flipText(flipFrom, shown, progress)
        }
        view.text = shown
        view.postDelayed(tick, if (flipStart > 0) 30L else 500L)
    }

    private companion object {
        const val TURN = 4000L
        const val FLIP = 700L

        /** From 0, all of from, to 1, all of into: the letters turn to dots in a wave, then the new ones turn back. */
        fun flipText(from: String, into: String, part: Double): String {
            fun wave(text: String, part: Double, shown: Boolean) = text.mapIndexed { i, c ->
                val turned = part * (text.length + 3) > i + 1
                if (c != ' ' && turned != shown) '·' else c
            }.joinToString("")
            return if (part < 0.5) wave(from, part * 2, false) else wave(into, (part - 0.5) * 2, true)
        }
    }
}
