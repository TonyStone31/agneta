package us.tonystone.agneta

import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri

/** What is known of the other apps on the phone. */
object Apps {
    /**
     * Browsers that are believed when they say which page they show, by their
     * signature. Any other app could say it shows the page of a bank. From
     * Google's list, https://www.gstatic.com/gpm-passkeys-privileged-apps/apps.json
     */
    private val BROWSERS = listOf(
        "f0fd6c5b410f25cb25c3b53346c8972fae30f8ee7411df910480ad6b2d60db83" to "com.android.chrome",
        "da633d34b69e63ae2103b49d53ce052fc5f7f3c53aab94fdc2a208bdfd14249c" to "com.chrome.beta",
        "3d7a1223019aa39d9ea0e3436ab7c0896bfb4fb679f4de5fe7c23f326c8f994a" to "com.chrome.beta com.chrome.dev",
        "9044ee5fee4bbc5e21dd44665431c4eb1f1f71a32716a0bc927bcbb39233cabf" to "com.chrome.dev",
        "9c2db70513515fdbfbbc585b3edf3d7123d4dc67c94ffd306361c1d79bbf18ac" to "com.brave.browser com.brave.browser_beta com.brave.browser_nightly",
        "01e1999710a82c2749b4d50c445dc85d670b6136089d0a766a73827c82a1eac9" to "com.microsoft.emmx com.microsoft.emmx.beta",
        "e8a78544655ba8c09817f732768f5689b1662ec4b2bc5a0bc0ec138d33ca3d1e" to "com.vivaldi.browser",
        "5d6afbf87f652af04647ada0df634cf22370900b164b09d50bd23aa2cb5285b8" to "com.opera.browser",
        "c6adb8b83c6d4c17d292afde56fd488a51d316ff8f2c11c5410223bff8a7dbb3" to "app.vanadium.browser",
        "a78b62a5165b4494b2fead9e76a280d22d937fee6251aece599446b2ea319b04" to "org.mozilla.firefox org.mozilla.firefox_beta",
        "5004779088e7f988d5bc5cc5f8798febf4f8cd084a1b2a46efd4c8ee4aeaf211" to "org.mozilla.fenix",
        "6203a473be36d64ee37f87fa500edbc79eab930610ab9b9fa4ca7d5c1f1b4ffc" to "org.mozilla.focus org.mozilla.klar",
        "34df0e7a9f1cf1892e45c056b4973cd81ccf148a4050d11aea4ac5a65f900a42" to "com.sec.android.app.sbrowser com.sec.android.app.sbrowser.beta",
        "bb7bb31c573c46a1da7fc5c528a6acf432108456feec50810c7f33694eb3d2d4" to "com.duckduckgo.mobile.android"
    ).flatMap { (signature, apps) -> apps.split(' ').map { it to signature } }

    private fun signers(context: Context, app: String): List<String> = runCatching {
        context.packageManager.getPackageInfo(app, PackageManager.GET_SIGNING_CERTIFICATES).signingInfo!!.apkContentsSigners
            .map { s -> Crypto.sha256(s.toByteArray()).joinToString("") { "%02x".format(it) } }.sorted()
    }.getOrDefault(emptyList())

    fun isBrowser(context: Context, app: String) = signers(context, app).singleOrNull()?.let { (app to it) in BROWSERS } == true

    /** What an app is remembered by: its name and its signature, as another one can come under the same name. Null when it cannot be told. */
    fun key(context: Context, app: String): String? =
        signers(context, app).joinToString("").takeIf { it != "" }?.let { "android:$app:" + if (it.length == 64) it.take(32) else hash(it) }

    private fun hash(text: String) = Crypto.sha256(text.toByteArray()).take(16).joinToString("") { "%02x".format(it) }

    /** As the app calls itself, on one line and not too long: the name could try to look like a part of a question. */
    fun name(context: Context, app: String): String =
        runCatching { context.packageManager.run { getApplicationLabel(getApplicationInfo(app, 0)).toString() } }.getOrDefault("")
            .replace(Regex("[\\p{C}\\s]+"), " ").trim().take(40).ifEmpty { app }

    fun installedBrowsers(context: Context) = BROWSERS.map { it.first }.distinct().filter { isBrowser(context, it) }

    /**
     * The browsers made from Chromium have a setting of their own for it. Null
     * for one that does not tell.
     */
    fun asksOthers(context: Context, browser: String): Boolean? = runCatching {
        val state = Uri.parse("content://$browser.AutofillThirdPartyModeContentProvider/autofill_third_party_mode")
        context.contentResolver.query(state, arrayOf("autofill_third_party_state"), null, null, null)?.use { if (it.moveToFirst()) it.getInt(0) != 0 else null }
    }.getOrNull()

    /** To the place in the browser's settings where that is chosen, or at least to the browser. */
    fun settingsOf(context: Context, browser: String): List<Intent> = listOfNotNull(
        Intent(Intent.ACTION_APPLICATION_PREFERENCES).addCategory(Intent.CATEGORY_DEFAULT).addCategory(Intent.CATEGORY_APP_BROWSER)
            .addCategory(Intent.CATEGORY_PREFERENCE).setPackage(browser),
        context.packageManager.getLaunchIntentForPackage(browser)
    )
}
