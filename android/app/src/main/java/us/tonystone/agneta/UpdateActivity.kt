package us.tonystone.agneta

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.text.format.DateUtils
import java.io.File
import kotlin.concurrent.thread

/** A newer version of this app that came from the computer and waits to be installed. */
object Update {
    private fun file(context: Context) = File(context.filesDir, "update.apk")

    private fun signers(info: PackageInfo) = info.signingInfo?.apkContentsSigners?.map { it.toCharsString() }?.toSet() ?: emptySet()

    /** Its version, or null when there is none that is newer, for this app and from the same maker. */
    fun version(context: Context): String? = version(context, file(context))

    private fun version(context: Context, file: File): String? {
        // the copy from Google Play is updated by Play
        if (BuildConfig.PLAY || !file.isFile) return null
        val packages = context.packageManager
        val own = packages.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
        val new = packages.getPackageArchiveInfo(file.path, PackageManager.GET_SIGNING_CERTIFICATES) ?: return null
        val fits = new.packageName == own.packageName && new.longVersionCode > own.longVersionCode &&
            signers(own).isNotEmpty() && signers(new) == signers(own)
        return if (fits) new.versionName else null
    }

    @Synchronized
    fun keep(context: Context, data: ByteArray): String? {
        val fresh = File(context.filesDir, "update.new")
        try {
            fresh.writeBytes(data)
            return version(context, fresh)?.takeIf { fresh.renameTo(file(context)) }
        } finally {
            fresh.delete()
        }
    }

    private fun prefs(context: Context) = context.getSharedPreferences("update", Context.MODE_PRIVATE)

    /** The person asked for a newer version: the next computer that calls is told. This app never goes on the Internet itself. */
    fun ask(context: Context) {
        prefs(context).edit().putBoolean("asked", true).apply()
        // a computer with a line open calls at once
        Talks.tellAll("changed")
    }

    fun isAsked(context: Context) = !BuildConfig.PLAY && prefs(context).getBoolean("asked", false)

    fun told(context: Context, computer: String) = prefs(context).edit().putBoolean("asked", false).putString("toldName", computer)
        .putLong("toldAt", System.currentTimeMillis()).putString("toldVersion", BuildConfig.VERSION_NAME).apply()

    /** The computer that was asked last, and when, while this version is the one it was asked for. */
    fun lastTold(context: Context): Pair<String, Long>? = prefs(context).takeIf { it.getString("toldVersion", "") == BuildConfig.VERSION_NAME }
        ?.let { (it.getString("toldName", "") ?: "") to it.getLong("toldAt", 0L) }?.takeIf { it.second > 0 }

    @Synchronized
    fun remove(context: Context) {
        file(context).delete()
    }

    /** Android asks the person, and tells the intent how it went. */
    fun install(context: Context, result: PendingIntent) {
        val installer = context.packageManager.packageInstaller
        installer.mySessions.forEach { runCatching { installer.abandonSession(it.sessionId) } }
        val wanted = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        wanted.setAppPackageName(context.packageName)
        val source = file(context)
        wanted.setSize(source.length())
        installer.openSession(installer.createSession(wanted)).use { session ->
            session.openWrite("agneta", 0, source.length()).use { out ->
                source.inputStream().use { it.copyTo(out) }
                session.fsync(out)
            }
            session.commit(result.intentSender)
        }
    }
}

/** Installs the version that came from the computer. */
class UpdateActivity : Activity() {
    private lateinit var screen: Screen
    private var busy = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        screen = Screen(this)
        setContentView(screen.view)
    }

    override fun onStart() {
        super.onStart()
        Talks.onScreen++
        Vault.cameBack()
    }

    override fun onStop() {
        Talks.onScreen--
        Vault.left()
        super.onStop()
    }

    /** Also after the person came back from the settings. */
    override fun onResume() {
        super.onResume()
        if (!busy) show("")
    }

    private fun show(problem: String) {
        busy = false
        screen.clear()
        val version = Update.version(this)
        if (version == null) {
            showAsked()
            return
        }
        screen.title("Agneta $version is here")
        screen.text("It came from your computer. This phone has version ${BuildConfig.VERSION_NAME}. Your passwords and the connection stay.")
        if (problem != "") screen.text(problem)
        if (packageManager.canRequestPackageInstalls())
            screen.button("Update") { install() }
        else {
            screen.text("Android asks once whether Agneta may install it. Allow it on the next page, then come back.")
            screen.button("Allow it") { startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))) }
        }
        screen.button("Not now") { finish() }
    }

    /** This app never goes on the Internet: new versions come from a computer, which is asked when it calls next. */
    private fun showAsked() {
        screen.title("Check for updates")
        screen.text("This phone has version ${BuildConfig.VERSION_NAME}.")
        if (Store(this).computers.isEmpty()) {
            screen.text("This app never uses the Internet. New versions come from a computer with Agneta, once one is connected in Settings. Without a computer, get them in the browser at tonystone.us/agneta/phone and install them over this one. Your passwords stay.")
            screen.button("Close") { finish() }
            return
        }
        val told = Update.lastTold(this)
        val name = told?.first?.ifEmpty { null } ?: "Your computer"
        when {
            // an answer older than an hour is asked for again
            Update.isAsked(this) || told == null || System.currentTimeMillis() - told.second > 3600_000 -> {
                Update.ask(this)
                screen.text(
                    "This app never uses the Internet. Your computer brings new versions: the next time it calls, it sends one if it has it, " +
                        "and a message here says so. That is right away when Agneta is unlocked there and the computer is near, otherwise within ten minutes."
                )
            }
            // a computer that has a newer one sends it within moments
            System.currentTimeMillis() - told.second < 2 * 60_000 -> screen.text("$name was asked just now. If it has a newer version, it comes in a moment.")
            else -> {
                screen.text("$name was asked ${DateUtils.getRelativeTimeSpanString(told.second)} and had no newer version.")
                screen.button("Ask again") { Update.ask(this); show("") }
            }
        }
        screen.text("The computer gets new versions itself, with \"Check for updates\" in its menu.")
        screen.button("Close") { finish() }
    }

    private fun install() {
        busy = true
        screen.clear()
        screen.title("One moment...")
        // Android adds what came of it
        val result = PendingIntent.getActivity(
            this, 3, Intent(this, UpdateActivity::class.java).setAction(RESULT), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        )
        thread(name = "install") {
            runCatching { Update.install(applicationContext, result) }
                .onFailure { runOnUiThread { show("The update could not be passed to Android. ${it.message}") } }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action != RESULT) return
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> {
                // the question of Android; afterwards this page is as before
                @Suppress("DEPRECATION")
                intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT)?.let(::startActivity)
                busy = false
            }
            PackageInstaller.STATUS_SUCCESS -> show("")
            PackageInstaller.STATUS_FAILURE_ABORTED -> show("The update was not installed.")
            else -> show("Android did not install the update. ${intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE) ?: ""}")
        }
    }

    private companion object {
        const val RESULT = "us.tonystone.agneta.INSTALLED"
    }
}
