package us.tonystone.agneta

import android.app.Activity
import android.app.AlertDialog
import android.content.Context

/**
 * What changed, once after the app was updated. The computer brings the app,
 * so the notes come inside it: assets/whatsnew, the version on the first line.
 */
object WhatsNew {
    fun showOnce(activity: Activity) {
        val prefs = activity.getSharedPreferences("notes", Context.MODE_PRIVATE)
        val seen = prefs.getString("seen", null)
        val now = BuildConfig.VERSION_NAME
        if (seen == now) return
        prefs.edit().putString("seen", now).apply()
        // a new install has nothing that changed, whether or not something is connected by now
        if (seen == null) return
        val lines = runCatching { activity.assets.open("whatsnew").bufferedReader().readLines() }.getOrNull() ?: return
        if (lines.firstOrNull()?.trim() != now) return
        // only this version's, up to the line with the one before
        val items = lines.drop(1).takeWhile { !it.trim().matches(Regex("""\d+(\.\d+)+""")) }.filter { it.isNotBlank() }
        if (items.isEmpty()) return
        AlertDialog.Builder(activity).setTitle("Agneta was updated")
            .setMessage("This is version $now. Here is what changed.\n\n" + items.joinToString("\n\n") { "• $it" })
            .setPositiveButton("Close", null).show()
    }
}
