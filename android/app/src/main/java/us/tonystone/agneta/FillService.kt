package us.tonystone.agneta

import android.app.ActivityOptions
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.SaveCallback
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.view.autofill.AutofillId
import android.widget.RemoteViews

/** Where a login is wanted, and the boxes for it. */
class Wanted(
    val app: String,
    /** The page, when a browser says so; "" in an app. */
    val site: String,
    /** The page an app says it shows, or that it shows one. Never trusted. */
    val claimed: String,
    val user: AutofillId?, val password: AutofillId?, val code: AutofillId?, val fresh: List<AutofillId>, val typedUser: String
) {
    val isSignUp get() = fresh.isNotEmpty() && password == null
    val host get() = site.substringAfter("://")
    val all get() = listOfNotNull(user, password, code) + fresh

    fun name(context: Context) = if (site != "") host else Apps.name(context, app)

    fun isSamePlaceAs(other: Wanted) = app == other.app && site == other.site && claimed == other.claimed

    fun into(intent: Intent): Intent = intent.putExtra("app", app).putExtra("site", site).putExtra("claimed", claimed).putExtra("user", user)
        .putExtra("password", password).putExtra("code", code).putExtra("fresh", fresh.toTypedArray()).putExtra("typed", typedUser)

    companion object {
        @Suppress("DEPRECATION")  // the newer ones begin with Android 13
        fun from(intent: Intent) = Wanted(
            intent.getStringExtra("app") ?: "", intent.getStringExtra("site") ?: "", intent.getStringExtra("claimed") ?: "",
            intent.getParcelableExtra("user"), intent.getParcelableExtra("password"), intent.getParcelableExtra("code"),
            intent.getParcelableArrayExtra("fresh")?.filterIsInstance<AutofillId>() ?: emptyList(), intent.getStringExtra("typed") ?: ""
        )

        fun from(context: Context, app: String, form: Form): Wanted {
            val isBrowser = Apps.isBrowser(context, app)
            return Wanted(app, if (isBrowser) form.site else "", if (isBrowser) "" else form.site.ifEmpty { if (form.isPage) "a page without an address" else "" }, form.user?.id, form.password?.id, form.code?.id,
                form.fresh.map { it.id }, form.user?.text ?: "")
        }
    }
}

/** Lives in memory only, between the service and FillActivity. */
object Filling {
    /** What was typed into a page or an app and is to be kept. */
    class Typed(val wanted: Wanted, val user: String, val password: String)
    var typed: Typed? = null
        private set
    /** The screen that asks about it has come. */
    var isShown = false
    const val KEPT_FOR = 300_000L
    private val forget = Runnable { typed = null }

    fun keep(value: Typed?) {
        Talks.main.removeCallbacks(forget)
        typed = value
        isShown = false
        if (value != null) Talks.main.postDelayed(forget, KEPT_FOR)
    }

    /** The login filled in last, for the password on the next page, or the code. Good until Agneta locks. */
    private class Last(val wanted: Wanted, val id: String, val round: Int)
    private var last: Last? = null

    fun used(wanted: Wanted, entry: Entry) {
        last = Last(wanted, entry.id, Vault.round)
    }

    fun isLast(wanted: Wanted, entry: Entry) = last?.let { it.round == Vault.round && it.id == entry.id && it.wanted.isSamePlaceAs(wanted) } == true

    /** The logins that belong there, the best first. Each has the number of Vault.siteScore. */
    fun fitting(context: Context, wanted: Wanted): List<Pair<Entry, Int>> {
        val onlyCode = wanted.code != null && wanted.all.size == 1
        val logins = Vault.entries?.filter { it.isLogin && (!onlyCode || it.codeSecret != "") } ?: return emptyList()
        val key = Apps.key(context, wanted.app)
        return logins.map {
            it to when {
                wanted.site != "" -> Vault.siteScore(wanted.site, it.url)
                // a page inside an app can be anybody's, so it is only a hint for the list
                wanted.claimed != "" -> Vault.siteScore(wanted.claimed, it.url).coerceAtMost(1)
                key != null && key in it.programs -> 3
                else -> 0
            }
        }.filter { it.second > 0 }.sortedWith(compareByDescending<Pair<Entry, Int>> { isLast(wanted, it.first) }.thenByDescending { it.second })
    }
}

/**
 * Android asks here when a box for a login is tapped. The answer is a line
 * under the box and never a password: that one leaves the vault in
 * FillActivity, after the line was tapped and the vault is open.
 */
class FillService : AutofillService() {
    override fun onFillRequest(request: FillRequest, stop: CancellationSignal, callback: FillCallback) {
        val structure = request.fillContexts.last().structure
        val app = structure.activityComponent.packageName
        val form = if (app == packageName || !Vault.exists(this)) null else Form.read(structure, request.fillContexts.last().focusedId)
        val wanted = form?.takeIf { it.isLogin }?.let { Wanted.from(this, app, it) }
        // a browser's own boxes are for addresses and searches
        if (wanted == null || wanted.site == "" && Apps.isBrowser(this, app)) return callback.onSuccess(null)
        Vault.lockWhenOld()
        val answer = FillResponse.Builder()
        // Android shows three lines without scrolling
        if (!wanted.isSignUp) for ((entry, score) in Filling.fitting(this, wanted).take(2))
            if (score == 3) answer.addDataset(line(wanted, entry.title, entry.user, entry.id))
        answer.addDataset(line(wanted, if (Vault.entries == null || wanted.isSignUp) "Agneta" else "Agneta: all logins", if (wanted.isSignUp) "New login for ${wanted.name(this)}" else wanted.name(this), null))
        saving(wanted)?.let(answer::setSaveInfo)
        callback.onSuccess(answer.build())
    }

    private fun line(wanted: Wanted, title: String, below: String, id: String?): Dataset {
        val view = RemoteViews(packageName, R.layout.fill_line).apply {
            setTextViewText(R.id.title, title)
            setTextViewText(R.id.below, below)
        }
        @Suppress("DEPRECATION")  // the newer one begins with Android 13
        return Dataset.Builder(view).apply {
            wanted.all.forEach { setValue(it, null) }
            setAuthentication(open(wanted.into(Intent(this@FillService, FillActivity::class.java)).putExtra("entry", id).putExtra("all", id == null && Vault.entries != null)).intentSender)
        }.build()
    }

    private fun open(intent: Intent): PendingIntent {
        number = (number + 1) % 100  // a line of a page before this one keeps its own
        // the other app starts it, and Android 14 wants to be told that this is meant
        val options = if (Build.VERSION.SDK_INT < 34) null else ActivityOptions.makeBasic()
            .setPendingIntentCreatorBackgroundActivityStartMode(ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED).toBundle()
        return PendingIntent.getActivity(this, number, intent, PendingIntent.FLAG_CANCEL_CURRENT or PendingIntent.FLAG_IMMUTABLE, options)
    }

    /** Android offers to keep what was typed once the page is sent. */
    private fun saving(wanted: Wanted): SaveInfo? {
        val password = wanted.fresh.firstOrNull() ?: wanted.password
        if (password != null) return SaveInfo.Builder(SaveInfo.SAVE_DATA_TYPE_PASSWORD or SaveInfo.SAVE_DATA_TYPE_USERNAME, arrayOf(password)).apply {
            wanted.user?.let { setOptionalIds(arrayOf(it)) }
            // many apps stay in the same window after the login
            setFlags(SaveInfo.FLAG_SAVE_ON_ALL_VIEWS_INVISIBLE)
        }.build()
        // the password comes on the next page
        return wanted.user?.let { SaveInfo.Builder(SaveInfo.SAVE_DATA_TYPE_USERNAME, arrayOf(it)).setFlags(SaveInfo.FLAG_DELAY_SAVE).build() }
    }

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val app = request.fillContexts.last().structure.activityComponent.packageName
        val forms = request.fillContexts.map { Form.read(it.structure, it.focusedId) }
        val form = forms.lastOrNull { f -> (f.fresh + listOfNotNull(f.password)).any { it.text != "" } }
        if (form == null || !Vault.exists(this)) return callback.onSuccess()
        val wanted = Wanted.from(this, app, form)
        // the name was typed on an earlier page of the same site
        val user = forms.lastOrNull { f -> f.user?.text?.isNotBlank() == true && (f.site == form.site || Vault.siteScore(form.site, f.site) > 0) }?.user?.text ?: ""
        Filling.keep(Filling.Typed(wanted, user.trim(), (form.fresh + listOfNotNull(form.password)).first { it.text != "" }.text))
        val screen = open(Intent(this, FillActivity::class.java).putExtra("save", true))
        callback.onSuccess(screen.intentSender)
        // Android 14 does not always let the screen come by itself
        val typed = Filling.typed
        Talks.main.postDelayed({ if (typed === Filling.typed && !Filling.isShown) remind(wanted, screen) }, 1500)
    }

    private fun remind(wanted: Wanted, screen: PendingIntent) {
        val notifications = getSystemService(NotificationManager::class.java)
        notifications.createNotificationChannel(NotificationChannel(SAVING, "New logins to keep", NotificationManager.IMPORTANCE_HIGH))
        notifications.notify(SAVE_NOTE, Notification.Builder(this, SAVING).setSmallIcon(R.drawable.ic_key).setContentTitle("Keep the login for ${wanted.name(this)}?")
            .setContentText("Tap to save it in Agneta.").setContentIntent(screen).setAutoCancel(true).setTimeoutAfter(Filling.KEPT_FOR).build())
    }

    companion object {
        const val SAVE_NOTE = 4
        private const val SAVING = "saving"
        private var number = 0
    }
}
