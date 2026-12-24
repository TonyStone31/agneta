package us.tonystone.agneta

import android.app.Activity
import android.app.AlertDialog
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.graphics.drawable.AnimatedImageDrawable
import android.graphics.drawable.Drawable
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import org.json.JSONObject
import java.nio.ByteBuffer
import java.nio.charset.CodingErrorAction
import kotlin.concurrent.thread

/**
 * The files of an entry on the phone: reading, saving, adding and taking off.
 * Another app can read a file after a word that it may keep a copy.
 */
class AttachedFiles(
    private val activity: Activity, private val ask: (AlertDialog.Builder) -> Unit,
    private val change: (JSONObject, () -> Unit) -> Unit, private val update: () -> Unit
) : EntryPage.Files {
    /** The entry a file is being chosen for. */
    private var addingTo: String? = null
    var entryId: () -> String? = { null }

    override fun isHere(attached: Attached) = Vault.hasFile(activity, attached)

    /** The preview is made on a thread, and the bytes go before it comes to the screen. */
    fun preview(attached: Attached, done: (Result<Preview>) -> Unit) {
        val round = Vault.round
        thread(name = "file") {
            val result = runCatching {
                val data = Vault.openAttached(activity, attached)
                try {
                    val moving = animation(data)
                    val picture = if (moving == null) picture(data) else null
                    Preview(picture, if (moving == null && picture == null) text(attached.name, data) else null, moving)
                } finally {
                    data.fill(0)
                }
            }
            activity.runOnUiThread {
                if (!activity.isDestroyed && round == Vault.round) done(result)
            }
        }
    }

    /** An animation keeps reading its bytes while it plays: they are wiped when it is put away. */
    class Moving(val drawable: Drawable, val bytes: ByteArray) {
        fun stop() {
            (drawable as? AnimatedImageDrawable)?.stop()
            bytes.fill(0)
        }
    }

    data class Preview(val picture: Bitmap?, val text: String?, val moving: Moving? = null)

    /** A GIF, or a WebP with more than one picture: null for anything else. */
    private fun animation(data: ByteArray): Moving? {
        val head = String(data, 0, minOf(64, data.size), Charsets.ISO_8859_1)
        val isAnimation = head.startsWith("GIF8") || (head.startsWith("RIFF") && head.regionMatches(8, "WEBP", 0, 4) && "ANIM" in head)
        if (!isAnimation) return null
        val bytes = data.copyOf()
        return runCatching {
            val drawable = ImageDecoder.decodeDrawable(ImageDecoder.createSource(ByteBuffer.wrap(bytes))) { decoder, info, _ ->
                var sample = 1
                while (maxOf(info.size.width, info.size.height) / sample > MOST_PIXELS) sample *= 2
                decoder.setTargetSampleSize(sample)
            }
            if (drawable is AnimatedImageDrawable) Moving(drawable, bytes) else { bytes.fill(0); null }
        }.getOrElse { bytes.fill(0); null }
    }

    fun choosePlace(attached: Attached): Boolean {
        val create = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
            .setType(CopyProvider.typeOf(attached.name)).putExtra(Intent.EXTRA_TITLE, attached.name)
        return runCatching { activity.startActivityForResult(create, SAVE_CODE) }
            .onFailure { say("This phone has no app to choose a folder with.") }.isSuccess
    }

    fun save(attached: Attached, where: Uri) = thread(name = "file") {
        val problem = runCatching {
            val data = Vault.openAttached(activity, attached)
            try {
                (activity.contentResolver.openOutputStream(where, "wt") ?: throw VaultException("That folder cannot be written to. Choose another.")).use { it.write(data) }
            } finally {
                data.fill(0)
            }
        }.exceptionOrNull()
        activity.runOnUiThread {
            say(if (problem == null) "File saved." else "The file was not saved. ${problem.message ?: ""}".trim())
        }
    }

    fun askToOpen(attached: Attached) {
        val round = Vault.round
        ask(AlertDialog.Builder(activity).setTitle("Open with another app?")
            .setMessage("The app you choose next can read \"${attached.name}\", and some apps keep a copy of what they open. Agneta takes its own copy away when you come back.")
            .setPositiveButton("Open with...") { _, _ ->
                thread(name = "file") {
                    val result = runCatching { Vault.openAttached(activity, attached) }
                    activity.runOnUiThread {
                        result.onSuccess { data ->
                            try {
                                if (!activity.isDestroyed && round == Vault.round) openElsewhere(attached.name, data)
                            } finally {
                                data.fill(0)
                            }
                        }.onFailure { if (!activity.isDestroyed && round == Vault.round) say(it.message ?: "The file could not be opened.") }
                    }
                }
            }
            .setNegativeButton("Cancel", null))
    }

    private fun say(text: String) = Toast.makeText(activity, text, Toast.LENGTH_LONG).show()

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
        runCatching {
            val uri = CopyProvider.openForView(activity, name, data)
            val view = Intent(Intent.ACTION_VIEW).setDataAndType(uri, CopyProvider.typeOf(name)).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            activity.startActivity(Intent.createChooser(view, null).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
        }.onFailure {
            CopyProvider.dropOpened(activity)
            say("The file could not be opened with another app.")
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
            val result = runCatching { read(activity, where) }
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
        ask(AlertDialog.Builder(activity).setTitle("Remove the file from this entry?")
            .setMessage("\"${attached.name}\" is removed from this entry, here now and on your other devices with the next sync.")
            .setPositiveButton("Remove") { _, _ -> change(JSONObject().put("id", entry).put("dropattach", attached.id)) { update() } }
            .setNegativeButton("Cancel", null))
    }

    companion object {
        // apart from the others: 41 Keyboard, 42 CopySaver, 45 the picture of a code, 46 Importer
        const val CODE = 47
        const val SAVE_CODE = 48

        /** The name another app gives a file, "file" for none. */
        fun nameOf(context: Context, where: Uri): String = runCatching {
            context.contentResolver.query(where, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                if (it.moveToFirst()) it.getString(0) else null
            }
        }.getOrNull()?.takeIf { it.isNotBlank() } ?: "file"

        /** The name and all of the file, as it is. Not on the main thread. */
        fun read(context: Context, where: Uri): Pair<String, ByteArray> {
            val name = nameOf(context, where)
            val data = context.contentResolver.openInputStream(where)?.use { input ->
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
            return name to data
        }

        private const val MOST_PIXELS = 2048
        private const val MOST_TEXT = 1024 * 1024
        private const val MOST_FILE = 100 * 1024 * 1024
        // text inside, but better read by an app made for it
        private val NOT_TEXT = setOf("pdf", "svg", "html", "htm", "rtf")
    }
}
