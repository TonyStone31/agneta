package us.tonystone.agneta

import android.app.AlertDialog
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import android.widget.Toast
import kotlin.concurrent.thread

/** Brings the passwords over from a LastPass export. lastpassimport.pas reads it. */
class Importer(private val activity: MainActivity, private val ask: (AlertDialog.Builder) -> Unit, private val done: () -> Unit) {
    private var export: ByteArray? = null
    private var where: Uri? = null

    private fun box(title: String, text: String) = AlertDialog.Builder(activity).setTitle(title).setMessage(text)
    private fun say(text: String) = ask(box("Import from LastPass", text).setPositiveButton("OK", null))

    fun begin() = ask(box("Import from LastPass", "First export your passwords in LastPass, preferably on its web site: there, under Advanced options, choose Export. " +
        "It saves a CSV file with every password readable, not locked.\n\nChoose that file next. Once Agneta has checked it, delete the file.")
        .setPositiveButton("Choose the file...") { _, _ ->
            runCatching { activity.startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*"), CODE) }
                .onFailure { Toast.makeText(activity, "This phone has no app to choose a file with.", Toast.LENGTH_LONG).show() }
        }
        .setNegativeButton("Cancel", null))

    /** Also when Agneta locks. */
    fun forget() {
        export?.fill(0)
        export = null
        where = null
    }

    /** For onActivityResult. False when it is not about this. */
    fun answered(code: Int, ok: Boolean, data: Intent?): Boolean {
        if (code != CODE) return false
        val uri = data?.data?.takeIf { ok } ?: return true
        val round = Vault.round
        thread(name = "export") {
            val result = runCatching {
                val bytes = (activity.contentResolver.openInputStream(uri) ?: throw VaultException("The file cannot be read.")).use { it.readNBytes(MOST_BYTES + 1) }
                if (bytes.size > MOST_BYTES) throw VaultException("The file is too big for an export.")
                bytes to Vault.lookAtExport(bytes)
            }
            activity.runOnUiThread {
                if (round != Vault.round || Vault.entries == null || activity.isDestroyed) {
                    result.getOrNull()?.first?.fill(0)
                    Toast.makeText(activity, "Agneta locked meanwhile. Unlock it and choose the file again.", Toast.LENGTH_LONG).show()
                    return@runOnUiThread
                }
                result.onFailure { say(it.message ?: "The file cannot be read.") }.onSuccess { (bytes, about) ->
                    forget()
                    export = bytes
                    where = uri
                    if (about.hasCoded) ask(box("Coded characters", "Some fields have text like &amp; where a plain & may be meant. LastPass does this when the export is copied from a web page.\n\nTurn it back into plain characters?")
                        .setPositiveButton("Turn back") { _, _ -> confirm(about, true) }
                        .setNegativeButton("Keep as it is") { _, _ -> confirm(about, false) }
                        .setNeutralButton("Cancel") { _, _ -> forget() })
                    else confirm(about, false)
                }
            }
        }
        return true
    }

    private fun confirm(about: Vault.Export, decode: Boolean) = ask(box("Import from LastPass", "Logins in the export: ${about.logins}. Notes: ${about.notes}." +
        if (Vault.entries.isNullOrEmpty()) "" else "\n\nThe vault already has ${Vault.entries!!.size} entries. What is already there in full is not added twice.")
        .setPositiveButton("Add them") { _, _ -> add(decode) }
        .setNegativeButton("Cancel") { _, _ -> forget() }
        .setOnCancelListener { forget() })

    private fun add(decode: Boolean) {
        val bytes = export ?: return
        Vault.addExport(activity, bytes, decode) { counts, odd, problem ->
            val file = where
            forget()
            if (activity.isDestroyed) return@addExport
            if (problem != null) return@addExport say("Nothing was added. $problem")
            done()
            val text = "Added: ${counts[0]}. The vault was compared with the export, and every field matches.\n\nThe CSV holds all passwords in plain text: delete it now. " +
                "Attachments are not in it." + if (odd.isEmpty()) "" else "\n\nWorth a look, because the rows are unusual:\n" + odd.take(20).joinToString("\n")
            ask(box("Import from LastPass", text)
                .setPositiveButton("Delete the CSV") { _, _ -> delete(file); offerCards(counts[1]) }
                .setNegativeButton("Keep it") { _, _ -> offerCards(counts[1]) })
        }
    }

    /** LastPass exports its cards and addresses as notes. */
    private fun offerCards(count: Int) {
        if (count == 0 || Vault.entries == null) return
        ask(box("Cards and addresses", "LastPass notes with a card or an address: $count.\n\nAgneta can turn them into cards and people. Nothing in them is lost, and the notes stay in the trash for ${MainActivity.TRASH_DAYS} days." +
            if (Vault.isOnlyHere(activity)) "" else "\n\nUpdate Agneta on your computers first. An older one cannot open a vault with cards.")
            .setPositiveButton("Turn into cards") { _, _ ->
                Vault.turnNotes(activity) { turned, problem ->
                    if (activity.isDestroyed) return@turnNotes
                    if (problem != null) say("Nothing was changed. $problem")
                    else {
                        done()
                        Toast.makeText(activity, "Turned into cards and people: $turned.", Toast.LENGTH_LONG).show()
                    }
                }
            }
            .setNegativeButton("Not now", null))
    }

    private fun delete(file: Uri?) {
        val isGone = runCatching { DocumentsContract.deleteDocument(activity.contentResolver, file!!) }.getOrDefault(false)
        Toast.makeText(activity, if (isGone) "The CSV was deleted." else "The CSV could not be deleted from here. Delete it in the app where it is.", Toast.LENGTH_LONG).show()
    }

    private companion object {
        const val CODE = 46
        const val MOST_BYTES = 32 * 1024 * 1024
    }
}
