package us.tonystone.agneta

import android.annotation.SuppressLint
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.view.View
import kotlin.math.PI
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/** The time a one-time code has left, as sand, with the seconds in a badge. hourglass.pas draws the same one. */
@SuppressLint("ViewConstructor")
class HourglassView(private val pieces: Pieces) : View(pieces.activity) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val path = Path()
    private val ink = pieces.ink.defaultColor
    private val share = DoubleArray(STEPS + 1)
    private var period = 30.0
    private var endsAt = 0L
    private val again = Runnable { invalidate() }

    init {
        for (i in 1..STEPS) share[i] = share[i - 1] + halfWidth((i - 0.5) / STEPS)
        for (i in 1..STEPS) share[i] /= share[STEPS]
    }

    /** Told each second; what is between two of them it knows by itself. */
    fun run(period: Int) {
        val now = System.currentTimeMillis()
        this.period = period.toDouble()
        endsAt = (now / 1000 / period + 1) * period * 1000
        contentDescription = "${(endsAt - now + 999) / 1000} seconds left"
        invalidate()
    }

    override fun onDraw(canvas: Canvas) {
        if (endsAt == 0L) return
        val all = (period * 1000).toLong()
        val rest = ((endsAt - System.currentTimeMillis()).mod(all)) / 1000.0
        val sand = sandColor(rest / period)
        val glass = height.toFloat()
        val size = min(glass / 2.45f, height / 2f)
        val turn = if (period - rest < TURN) PI * (1 - cos(PI * (period - rest) / TURN)) / 2 else 0.0

        canvas.save()
        canvas.translate(glass / 2, height / 2f)
        canvas.scale(size, size)
        canvas.rotate(Math.toDegrees(turn).toFloat())
        for (side in listOf(-1, 1)) {
            bulb(side, 0.0, 1.0, 0.0, 0.0)
            paint.style = Paint.Style.FILL
            paint.color = mix(ink and 0xFFFFFF, ink, 0.08f)
            canvas.drawPath(path, paint)
            paint.style = Paint.Style.STROKE
            paint.strokeWidth = 0.05f
            paint.color = mix(ink and 0xFFFFFF, ink, 0.45f)
            canvas.drawPath(path, paint)
        }
        paint.style = Paint.Style.FILL
        paint.color = sand
        if (turn > 0) {
            // the lower bulb goes up, and its sand slides from the cap to the neck
            val empty = (1 - FILLED) * (1 - turn / PI)
            if (bulb(1, level(empty), level(empty + FILLED), 0.07, 0.0)) canvas.drawPath(path, paint)
        } else {
            val left = rest / period
            val top = level(FILLED * left)
            val down = level(1 - FILLED * (1 - left))
            if (bulb(-1, 0.0, top, 0.07, -min(0.14, top * 0.3))) canvas.drawPath(path, paint)
            if (bulb(1, down, 1.0, 0.07, min(0.16, (1 - down) * 0.8))) canvas.drawPath(path, paint)
            for (i in 0..3) {
                val y = (((period - rest) * 1.6 + i / 4.0) % 1 * down * BULB).toFloat()
                canvas.drawCircle(0f, y, 0.05f, paint)
            }
        }
        paint.color = if (pieces.isDark) FRAME_DARK else FRAME
        canvas.drawRoundRect(-0.62f, -1f, 0.62f, -0.84f, 0.06f, 0.06f, paint)
        canvas.drawRoundRect(-0.62f, 0.84f, 0.62f, 1f, 0.06f, 0.06f, paint)
        canvas.restore()

        val tall = pieces.dp(24).toFloat()
        val from = glass
        val to = width - pieces.dp(4).toFloat()
        paint.color = sand
        canvas.drawRoundRect(from, (height - tall) / 2, to, (height + tall) / 2, tall / 2, tall / 2, paint)
        paint.color = Color.WHITE
        paint.typeface = Typeface.DEFAULT_BOLD
        paint.textAlign = Paint.Align.CENTER
        paint.textSize = tall * 0.6f
        canvas.drawText(ceil(rest).toInt().toString(), (from + to) / 2, height / 2f - (paint.ascent() + paint.descent()) / 2, paint)
        // one redraw waits at a time; quick only while the glass turns
        removeCallbacks(again)
        if (isShown) postDelayed(again, if (turn > 0) 16L else 100L)
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(again)
        super.onDetachedFromWindow()
    }

    /** Into path: a bulb between two levels from the neck. bump raises the middle of its upper end. */
    private fun bulb(side: Int, low: Double, high: Double, margin: Double, bump: Double): Boolean {
        if (high - low < 0.01) return false
        path.rewind()
        fun line(sign: Int, i: Int) {
            val u = low + (high - low) * i / STEPS
            val x = (sign * max(0.02, halfWidth(u) - margin)).toFloat()
            val y = (side * u * BULB).toFloat()
            if (path.isEmpty) path.moveTo(x, y) else path.lineTo(x, y)
        }
        for (i in 0..STEPS) line(1, i)
        if (side < 0) path.lineTo(0f, (side * high * BULB - bump).toFloat())
        for (i in STEPS downTo 0) line(-1, i)
        if (side > 0) path.lineTo(0f, (side * low * BULB - bump).toFloat())
        path.close()
        return true
    }

    private fun level(part: Double): Double {
        for (i in 1..STEPS) if (share[i] >= part) return (i - 1 + (part - share[i - 1]) / (share[i] - share[i - 1])) / STEPS
        return 1.0
    }

    private companion object {
        const val STEPS = 24
        const val BULB = 0.82
        const val FILLED = 0.8
        const val TURN = 0.7
        val GREEN = Color.rgb(58, 154, 75)
        val AMBER = Color.rgb(200, 120, 20)
        val RED = Color.rgb(210, 58, 58)
        val FRAME = Color.rgb(160, 72, 90)
        val FRAME_DARK = Color.rgb(202, 152, 163)

        fun halfWidth(u: Double) = 0.05 + 0.47 * sin(min(1.0, u * 1.2) * PI / 2).pow(1.4)

        fun mix(a: Int, b: Int, part: Float) = Color.argb(
            (Color.alpha(a) + (Color.alpha(b) - Color.alpha(a)) * part).toInt(), (Color.red(a) + (Color.red(b) - Color.red(a)) * part).toInt(),
            (Color.green(a) + (Color.green(b) - Color.green(a)) * part).toInt(), (Color.blue(a) + (Color.blue(b) - Color.blue(a)) * part).toInt())

        fun sandColor(part: Double) = when {
            part > 0.5 -> GREEN
            part > 0.3 -> mix(AMBER, GREEN, ((part - 0.3) / 0.2).toFloat())
            else -> mix(RED, AMBER, ((part - 0.12) / 0.18).coerceIn(0.0, 1.0).toFloat())
        }
    }
}
