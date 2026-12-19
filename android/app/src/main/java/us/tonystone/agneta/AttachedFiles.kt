package us.tonystone.agneta

import android.app.Activity
import android.app.AlertDialog
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Typeface
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.ImageView
import android.widget.ScrollView
import android.widget.TextView
import android.widget.Toast
import org.json.JSONObject
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import kotlin.concurrent.thread

/**
 * The files of an entry on the phone. Pictures and text Agneta shows itself;
 * any other kind goes to an app the person picks, after a word that this app
 * can read it.
 */
class AttachedFiles(
    private val activity: Activity, private val ask: (AlertDialog.Builder) -> Unit,
    private val change: (JSONObject, () -> Unit) -> Unit, private val update: () -> Unit
) : EntryPage.Files {
    /** The entry a file is being chosen for. */
    private var addingTo: String? = null
    var entryId: () -> String? = { null }

    override fun isHere(attached: Attached) = Vault.hasFile(activity, attached)

    override fun open(attached: Attached) {
        thread(name = "file") {
            val result = runCatching { Vault.openAttached(activity, attached) }
            activity.runOnUiThread {
                if (activity.isDestroyed) return@runOnUiThread
                result.onSuccess { show(attached, it) }
                    .onFailure { Toast.makeText(activity, it.message ?: "The file could not be opened.", Toast.LENGTH_LONG).show() }
            }
        }
    }

    private fun show(attached: Attached, data: ByteArray) {
        val picture = picture(data)
        val text = if (picture == null) text(attached.name, data) else null
        when {
            picture != null -> ask(AlertDialog.Builder(activity).setTitle(attached.name)
                .setView(ImageView(activity).apply { setImageBitmap(picture); adjustViewBounds = true; contentDescription = attached.name })
                .setPositiveButton("Close", null))
            text != null -> ask(AlertDialog.Builder(activity).setTitle(attached.name)
                .setView(ScrollView(activity).apply {
                    addView(TextView(activity).apply {
                        this.text = text
                        setTextIsSelectable(true)
                        typeface = Typeface.MONOSPACE
                        val pad = (16 * resources.displayMetrics.density).toInt()
                        setPadding(pad, pad / 2, pad, pad / 2)
                    })
                })
                .setPositiveButton("Close", null))
            else -> ask(AlertDialog.Builder(activity).setTitle("Open with another app?")
                .setMessage("Agneta cannot show this kind of file itself. The app you choose next can read \"${attached.name}\", and some apps keep a copy of what they open. Agneta takes its own copy away when you come back.")
                .setPositiveButton("Open with...") { _, _ -> openElsewhere(attached.name, data) }
                .setNegativeButton("Cancel") { _, _ -> data.fill(0) })
        }
        if (picture != null || text != null) data.fill(0)
    }

    /** Null for what is no picture. Large ones are made smaller for the screen. */
    private fun picture(data: ByteArray): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > MOST_PIXELS) sample *= 2
        return runCatching { BitmapFactory.decodeByteArray(data, 0, data.size, BitmapFactory.Options().apply { inSampleSize = sample }) }.getOrNull()
    }

    /** Null for what is no text, or too long to read here. */
    private fun text(name: String, data: ByteArray): String? {
        if (data.size > MOST_TEXT || name.substringAfterLast('.', "").lowercase() in NOT_TEXT) return null
        val decoder = Charsets.UTF_8.newDecoder().onMalformedInput(CodingErrorAction.REPORT).onUnmappableCharacter(CodingErrorAction.REPORT)
        val text = runCatching { decoder.decode(ByteBuffer.wrap(data)).toString() }.getOrNull() ?: return null
        // control characters other than line ends and tabs: something else
        return text.takeIf { t -> t.none { it < ' ' && it !in "\n\r\t\u000c" } }
    }

    private fun openElsewhere(name: String, data: ByteArray) {
        val uri = try {
            CopyProvider.openForView(activity, name, data)
        } finally {
            data.fill(0)
        }
        val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, CopyProvider.typeOf(name)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        runCatching { activity.startActivity(Intent.createChooser(view, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)) }
            .onFailure {
                CopyProvider.dropOpened(activity)
                Toast.makeText(activity, "No app on this phone opens this kind of file.", Toast.LENGTH_LONG).show()
            }
    }

    override fun add() {
        addingTo = entryId() ?: return
        runCatching { activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), CODE) }
            .onFailure { Toast.makeText(activity, "This phone has no app to choose a file with.", Toast.LENGTH_LONG).show() }
    }

    /** For onActivityResult. */
    fun chosen(ok: Boolean, where: Uri?) {
        val entry = addingTo ?: return
        addingTo = null
        if (!ok || where == null) return
        thread(name = "file") {
            val result = runCatching {
                val name = activity.contentResolver.query(where, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                }?.takeIf { it.isNotBlank() } ?: "file"
                val data = activity.contentResolver.openInputStream(where)?.use { input ->
                    // Android 12 has no readNBytes
                    val all = java.io.ByteArrayOutputStream()
                    val buffer = ByteArray(65536)
                    while (true) {
                        val count = input.read(buffer)
                        if (count < 0) break
                        all.write(buffer, 0, count)
                        if (all.size() > MOST_FILE) throw VaultException("The file is larger than 100 MB.")
                    }
                    all.toByteArray()
                } ?: throw VaultException("The file could not be read.")
                name to data
            }
            activity.runOnUiThread {
                if (activity.isDestroyed) return@runOnUiThread
                result.onFailure { Toast.makeText(activity, it.message ?: "The file could not be read.", Toast.LENGTH_LONG).show() }
                result.onSuccess { (name, data) ->
                    Vault.attach(activity, entry, name, data) { problem ->
                        data.fill(0)
                        if (problem != null) Toast.makeText(activity, "The file was not added. $problem", Toast.LENGTH_LONG).show()
                        else update()
                    }
                }
            }
        }
    }

    override fun drop(attached: Attached) {
        val entry = entryId() ?: return
        ask(AlertDialog.Builder(activity).setTitle("Take the file off?")
            .setMessage("\"${attached.name}\" is taken off this entry, here and on the computer with the next sync.")
            .setPositiveButton("Take off") { _, _ -> change(JSONObject().put("id", entry).put("dropattach", attached.id)) { update() } }
            .setNegativeButton("Cancel", null))
    }

    companion object {
        // apart from the others: 41 Keyboard, 42 CopySaver, 45 the picture of a code, 46 Importer
        const val CODE = 47
        private const val MOST_PIXELS = 2048
        private const val MOST_TEXT = 1024 * 1024
        private const val MOST_FILE = 100 * 1024 * 1024
        // text inside, but better read by an app made for it
        private val NOT_TEXT = setOf("pdf", "svg", "html", "htm", "rtf")
    }
}
