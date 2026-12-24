package us.tonystone.agneta

import android.graphics.Typeface
import android.text.format.Formatter
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import kotlin.math.abs

/** The files of one entry, with the selected one below the list. */
class FilesPage(private val pieces: Pieces, private val attachments: List<Attached>, selected: String,
                private val files: AttachedFiles, private val select: (String) -> Unit, private val save: (Attached) -> Unit) {
    private val activity = pieces.activity
    private val here = attachments.map(files::isHere)
    private val column = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL; setPadding(pieces.dp(12), 0, pieces.dp(12), pieces.dp(8)) }
    val view = column
    private val rows = LinearLayout(activity).apply { orientation = LinearLayout.VERTICAL }
    private val list = object : ScrollView(activity) {
        override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
            // Leave most of the page for the file itself, even with many files.
            super.onMeasure(widthMeasureSpec, MeasureSpec.makeMeasureSpec(MeasureSpec.getSize(heightMeasureSpec) / 3, MeasureSpec.AT_MOST))
        }
    }.apply { addView(rows) }
    private val preview = object : FrameLayout(activity) {
        private var x = 0f
        private var y = 0f

        override fun dispatchTouchEvent(event: MotionEvent): Boolean {
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> { x = event.x; y = event.y }
                MotionEvent.ACTION_UP -> {
                    val dx = event.x - x
                    if (abs(dx) > pieces.dp(48) && abs(dx) > abs(event.y - y) * 1.5f) {
                        val cancel = MotionEvent.obtain(event).apply { action = MotionEvent.ACTION_CANCEL }
                        super.dispatchTouchEvent(cancel)
                        cancel.recycle()
                        val next = index + if (dx < 0) 1 else -1
                        if (next in attachments.indices) showFile(next)
                        return true
                    }
                }
            }
            return super.dispatchTouchEvent(event)
        }
    }.apply { isClickable = true }
    private val saveButton = pieces.textButton("Save to...") { save(attachments[index]) }
    private val openButton = pieces.textButton("Open with...") { files.askToOpen(attachments[index]) }
    private var index = 0
    private var request = 0
    private var closed = false
    /** The animation playing, whose bytes go when it is put away. */
    private var moving: AttachedFiles.Moving? = null

    init {
        column.addView(list, LinearLayout.LayoutParams(MATCH, WRAP))
        column.addView(preview, LinearLayout.LayoutParams(MATCH, 0, 1f))
        column.addView(LinearLayout(activity).apply {
            gravity = Gravity.CENTER
            addView(saveButton, LinearLayout.LayoutParams(0, WRAP, 1f))
            addView(openButton, LinearLayout.LayoutParams(0, WRAP, 1f))
        }, LinearLayout.LayoutParams(MATCH, WRAP))
        showFile(attachments.indexOfFirst { it.id == selected }.coerceAtLeast(0))
    }

    fun availabilityChanged() = attachments.map(files::isHere) != here

    fun close() {
        closed = true
        moving?.stop()
        moving = null
        preview.removeAllViews()
    }

    private fun showFile(which: Int) {
        index = which
        val attached = attachments[which]
        select(attached.id)
        rows.removeAllViews()
        for ((i, file) in attachments.withIndex()) {
            val row = LinearLayout(activity).apply {
                orientation = LinearLayout.VERTICAL
                setPadding(pieces.dp(8), pieces.dp(8), pieces.dp(8), pieces.dp(8))
                minimumHeight = pieces.dp(48)
                isSelected = i == which
                if (isSelected) background = pieces.panel()
                addView(pieces.label(file.name, 16f, pieces.ink).apply { if (i == which) typeface = Typeface.DEFAULT_BOLD })
                val size = Formatter.formatShortFileSize(activity, file.size)
                val kind = file.name.substringAfterLast('.', "").uppercase().ifEmpty { "File" }
                addView(pieces.label("$size  ·  $kind" + if (here[i]) "" else "\nNot on this phone yet, comes with the next sync", 14f, pieces.faint))
                isFocusable = true
                setOnClickListener { showFile(i) }
            }
            rows.addView(row, LinearLayout.LayoutParams(MATCH, WRAP))
            if (i == which) row.post { row.requestRectangleOnScreen(android.graphics.Rect(0, 0, row.width, row.height)) }
        }
        val now = ++request
        saveButton.isEnabled = here[which]
        openButton.isEnabled = here[which]
        if (!here[which]) {
            message("Not on this phone yet. It comes with the next sync.")
            return
        }
        message("Opening the file...")
        files.preview(attached) { result ->
            if (closed || request != now) { result.getOrNull()?.moving?.stop(); return@preview }
            result.onSuccess { shown ->
                val picture = shown.picture
                val text = shown.text
                val animation = shown.moving
                when {
                    animation != null -> {
                        put(ImageView(activity).apply {
                            setImageDrawable(animation.drawable)
                            scaleType = ImageView.ScaleType.FIT_CENTER
                            contentDescription = attached.name
                        })
                        moving = animation
                        (animation.drawable as? android.graphics.drawable.AnimatedImageDrawable)?.start()
                    }
                    picture != null -> put(ImageView(activity).apply {
                        setImageBitmap(picture)
                        scaleType = ImageView.ScaleType.FIT_CENTER
                        contentDescription = attached.name
                    })
                    text != null -> put(ScrollView(activity).apply {
                        addView(pieces.label(text, 16f, pieces.ink).apply {
                            typeface = Typeface.MONOSPACE
                            setTextIsSelectable(true)
                            setPadding(pieces.dp(8), pieces.dp(12), pieces.dp(8), pieces.dp(12))
                        })
                    })
                    else -> message("Agneta cannot show this kind of file yet.")
                }
            }.onFailure { message(it.message ?: "The file could not be opened.") }
        }
    }

    private fun put(child: View) {
        moving?.stop()
        moving = null
        preview.removeAllViews()
        preview.addView(child, FrameLayout.LayoutParams(MATCH, MATCH))
    }

    private fun message(text: String) = put(pieces.label(text, 16f, pieces.faint).apply {
        gravity = Gravity.CENTER
        setPadding(pieces.dp(12), pieces.dp(12), pieces.dp(12), pieces.dp(12))
    })
}
