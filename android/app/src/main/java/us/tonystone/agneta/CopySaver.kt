package us.tonystone.agneta

import android.app.Activity
import android.app.AlertDialog
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import java.time.LocalDate
import kotlin.concurrent.thread

/** The vault file as it is, locked, saved where the person wants it. */
class CopySaver(private val activity: Activity, private val done: () -> Unit = {}) {
    /** The files of attachments lie beside the vault, on this phone too, and a copy of the vault does not hold them. */
    private val hasFiles get() = Vault.fileIds(activity).isNotEmpty() || (Vault.entries.orEmpty() + Vault.trash).any { it.attachments.isNotEmpty() }

    fun question(): AlertDialog.Builder = AlertDialog.Builder(activity).setTitle("Save a copy of the vault")
        .setMessage("The copy is locked with your master password, so it is safe to keep on a USB stick or in a cloud drive. " +
            "On a new phone or computer, choose \"Restore my vault from a saved copy...\" on Agneta's first screen, then unlock it with the master password " +
            "or the recovery words.\n\n\"Send...\" passes it to Bluetooth or another app. To receive it on Windows: Settings, Bluetooth, " +
            "\"Send or receive files via Bluetooth\", Receive." + if (hasFiles) "\n\nAttached files are not in the copy." else "")
        .setPositiveButton("Choose where") { _, _ -> choosePlace() }
        .setNeutralButton("Send...") { _, _ -> send() }
        .setNegativeButton("Cancel", null)

    fun choosePlace() {
        val create = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE, name())
        runCatching { activity.startActivityForResult(create, CODE) }
            .onFailure { say("This phone has no app to choose a folder with.") }
    }

    private fun name() = "agneta-vault-${LocalDate.now()}.agneta"
    private fun say(text: String) = Toast.makeText(activity, text, Toast.LENGTH_LONG).show()
    private fun data() = Vault.sealed(activity) ?: throw VaultException("The vault file cannot be read.")

    /** By Bluetooth, Quick Share or whatever the phone offers. A Windows computer takes it with
     *  "Send or receive files via Bluetooth", Receive. */
    private fun send() = runCatching {
        val uri = CopyProvider.offer(activity, name(), data())
        val send = Intent(Intent.ACTION_SEND).setType(CopyProvider.TYPE)
            .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        send.clipData = ClipData.newRawUri("", uri)
        activity.startActivity(Intent.createChooser(send, "Send the copy of the vault"))
        // whether it arrived is not told
        Vault.remindLater(activity)
        done()
    }.onFailure { say("The copy was not sent. ${it.message ?: ""}".trim()) }

    /** For onActivityResult. False when it is not about this. */
    fun answered(code: Int, result: Int, data: Intent?): Boolean {
        if (code != CODE) return false
        data?.data?.takeIf { result == Activity.RESULT_OK }?.let(::save)
        return true
    }

    /** Written, then read back and compared. */
    private fun save(where: Uri) = thread(name = "copy") {
        val problem = runCatching {
            val data = data()
            (activity.contentResolver.openOutputStream(where, "wt") ?: throw VaultException("That folder cannot be written to. Choose another.")).use { it.write(data) }
            val back = activity.contentResolver.openInputStream(where)?.use { it.readBytes() }
            if (back == null || !back.contentEquals(data)) throw VaultException("The saved copy does not match. Save it again, somewhere else.")
            Vault.markSaved(activity, data)
        }.exceptionOrNull()
        activity.runOnUiThread {
            say(if (problem == null) "Copy saved." else "The copy was not saved. ${problem.message ?: ""}".trim())
            if (problem == null && !activity.isDestroyed) done()
        }
    }

    private companion object {
        // Keyboard has 41
        const val CODE = 42
    }
}
