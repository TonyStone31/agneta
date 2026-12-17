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
    private val isAlone = Store(activity).computers.isEmpty()

    fun question(): AlertDialog.Builder = AlertDialog.Builder(activity).setTitle("Save a copy of the vault")
        .setMessage("The copy is locked with your master password, so it is safe to keep on a USB stick or in a cloud drive. " +
            "On a new phone or computer, choose \"Bring my vault from a saved copy...\" on Agneta's first screen, then unlock it with the master password " +
            "or the recovery words.\n\nSend... hands it to Bluetooth or another app. On Windows, take it with Settings, Bluetooth, " +
            "\"Send or receive files via Bluetooth\", Receive." + if (isAlone) "" else "\n\nAttachments stay on the computer and are not in the copy.")
        .setPositiveButton("Choose where") { _, _ -> choosePlace() }
        .setNeutralButton("Send...") { _, _ -> send() }
        .setNegativeButton("Cancel", null)

    fun choosePlace() {
        val create = Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
            .setType("application/octet-stream").putExtra(Intent.EXTRA_TITLE, name())
        runCatching { activity.startActivityForResult(create, CODE) }
            .onFailure { say("This phone has no place to save files.") }
    }

    private fun name() = "agneta-vault-${LocalDate.now()}.agneta"
    private fun say(text: String) = Toast.makeText(activity, text, Toast.LENGTH_LONG).show()
    private fun data() = Vault.sealed(activity) ?: throw VaultException("The file with the passwords cannot be read.")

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
            (activity.contentResolver.openOutputStream(where, "wt") ?: throw VaultException("The place cannot be written to.")).use { it.write(data) }
            val back = activity.contentResolver.openInputStream(where)?.use { it.readBytes() }
            if (back == null || !back.contentEquals(data)) throw VaultException("The copy that was written is not the same.")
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
