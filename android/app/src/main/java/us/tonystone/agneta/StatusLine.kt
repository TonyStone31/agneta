package us.tonystone.agneta

import android.os.SystemClock
import android.text.SpannableStringBuilder
import android.text.style.ForegroundColorSpan
import android.widget.TextView

/**
 * The line at the bottom: the computers with a dot, then the vault. When both
 * do not fit, they take turns, and the letters flip over to dots and back as
 * one gives way to the other. flipline.pas does the same on the computer.
 */
class StatusLine(private val view: TextView) {
    private var dot: Int? = null
    private var computers = ""
    private var vault = ""
    private var at = 0
    private var since = 0L
    private var flipFrom = ""
    private var flipStart = 0L
    private val tick = Runnable { draw() }

    fun show(dot: Int?, computers: String, vault: String) {
        this.dot = dot
        this.computers = computers
        this.vault = vault
        draw()
    }

    fun stop() = view.removeCallbacks(tick)

    private fun part(index: Int) = if (index == 0) computers else vault

    private fun draw() {
        view.removeCallbacks(tick)
        val room = view.width - view.paddingLeft - view.paddingRight
        val whole = if (computers == "") vault else "●  $computers   ·   $vault"
        val turns = computers != "" && room > 0 && view.paint.measureText(whole) > room
        if (!turns) {
            at = 0
            flipStart = 0
            view.text = withDot(whole, computers != "")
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
        var withDot = at == 0
        if (flipStart > 0) {
            val progress = (now - flipStart).toDouble() / FLIP
            if (progress >= 1) flipStart = 0 else {
                shown = flipText(flipFrom, shown, progress)
                if (progress < 0.5) withDot = at == 1
            }
        }
        view.text = withDot(if (withDot) "●  $shown" else "     $shown", withDot)
        view.postDelayed(tick, if (flipStart > 0) 30L else 500L)
    }

    private fun withDot(text: String, colored: Boolean): CharSequence {
        val color = dot
        if (!colored || color == null || !text.startsWith("●")) return text
        return SpannableStringBuilder(text).apply { setSpan(ForegroundColorSpan(color), 0, 1, 0) }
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
