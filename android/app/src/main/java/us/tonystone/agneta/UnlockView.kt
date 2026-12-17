package us.tonystone.agneta

import android.annotation.SuppressLint
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.os.SystemClock
import android.view.View
import kotlin.math.max
import kotlin.random.Random

/** Rows of scrambled bits, and a key that puts them in order as it passes. unlockshow.pas draws the same one. */
@SuppressLint("ViewConstructor")
class UnlockView(private val pieces: Pieces) : View(pieces.activity) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD) }
    private val ink = pieces.ink.defaultColor
    private val start = SystemClock.uptimeMillis()
    private var bits = BooleanArray(0)
    private var columns = 0
    private val again = Runnable { invalidate() }

    override fun onMeasure(widthSpec: Int, heightSpec: Int) =
        setMeasuredDimension(MeasureSpec.getSize(widthSpec), pieces.dp(ROWS * 18 + 8))

    override fun onDraw(canvas: Canvas) {
        val row = (height - pieces.dp(8)) / ROWS.toFloat()
        paint.textSize = row * 0.8f
        val cell = paint.measureText("0") * 1.35f
        val count = max(1, (width / cell).toInt())
        if (count != columns) {
            columns = count
            bits = BooleanArray(ROWS * count) { Random.nextBoolean() }
        }
        val left = (width - count * cell) / 2
        val time = (SystemClock.uptimeMillis() - start) / 1000.0
        // the key starts a little way in, so it shows at once
        val pass = (time + PASS * 0.3) % PASS / PASS
        val keyLength = row * 3.4f
        val keyX = (-keyLength + (width + 2 * keyLength) * pass).toFloat()

        paint.textAlign = Paint.Align.CENTER
        for (r in 0 until ROWS) for (c in 0 until count) {
            val i = r * count + c
            val x = left + (c + 0.5f) * cell
            val y = pieces.dp(4) + (r + 0.78f) * row
            // the key's own place stays clear
            if ((r == 1 || r == 2) && x > keyX - keyLength - cell / 2 && x < keyX + cell / 2) continue
            if (x < keyX - keyLength) {
                // in order: a quiet pattern in the wren's color
                paint.color = ACCENT
                canvas.drawText(if ((r + c) % 3 == 0) "1" else "0", x, y, paint)
            } else {
                if (Random.nextFloat() < 0.18f) bits[i] = !bits[i]
                paint.color = ink and 0xFFFFFF or ((90 + 50 * ((r * 7 + c * 3) % 5) / 4) shl 24)
                canvas.drawText(if (bits[i]) "1" else "0", x, y, paint)
            }
        }
        drawKey(canvas, keyX, pieces.dp(4) + 2 * row, row)
        removeCallbacks(again)
        if (isShown) postDelayed(again, 33L)
    }

    /** Lying down, the bow behind and the bit in front, at x the tip. */
    private fun drawKey(canvas: Canvas, x: Float, y: Float, row: Float) {
        val bow = row * 0.62f
        val shaft = row * 2.1f
        val thick = max(2f, row * 0.2f)
        paint.color = ACCENT
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = thick
        paint.strokeCap = Paint.Cap.ROUND
        canvas.drawCircle(x - shaft - bow, y, bow - thick / 2, paint)
        canvas.drawLine(x - shaft, y, x, y, paint)
        canvas.drawLine(x - thick, y, x - thick, y + row * 0.7f, paint)
        canvas.drawLine(x - row * 0.65f, y, x - row * 0.65f, y + row * 0.5f, paint)
        paint.style = Paint.Style.FILL
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(again)
        super.onDetachedFromWindow()
    }

    private companion object {
        const val ROWS = 4
        const val PASS = 1.6
        val ACCENT = Color.rgb(160, 72, 90)
    }
}
