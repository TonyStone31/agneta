package us.tonystone.agneta

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.view.autofill.AutofillManager
import android.widget.Toast

/** The steps until Android and the browsers ask Agneta for logins. Each shows whether it is done. */
class FillSetupActivity : Activity() {
    private lateinit var screen: Screen

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        screen = Screen(this)
        setContentView(screen.view)
    }

    /** Again after each visit to the settings. */
    override fun onStart() {
        super.onStart()
        Talks.onScreen++
        Vault.cameBack()
        show()
    }

    override fun onStop() {
        Talks.onScreen--
        Vault.left()
        super.onStop()
    }

    private fun show() {
        screen.clear()
        screen.title("Fill in your logins")
        screen.text("Agneta can fill in user names and passwords in apps and in the browser, and keep new ones.")
        val isChosen = isOn(this)
        step(1, "Make Agneta the autofill service", "Agneta is the autofill service", isChosen)
        if (!isChosen) {
            screen.text("Choose Agneta in the list that comes, and confirm it.")
            screen.button("Choose Agneta...") {
                open(listOf(Intent(Settings.ACTION_REQUEST_SET_AUTOFILL_SERVICE, Uri.parse("package:$packageName")), Intent(Settings.ACTION_SETTINGS)))
            }
            screen.text("If nothing comes, open the phone's settings, search for \"autofill\" and choose Agneta as the preferred service.")
        }
        var number = 2
        for (browser in Apps.installedBrowsers(this)) {
            val name = Apps.name(this, browser)
            val asks = Apps.asksOthers(this, browser)
            if (asks == null) {
                screen.text("$name does not say whether it asks Agneta. If nothing comes there, update it or use another browser.")
                continue
            }
            step(number++, "Let $name use Agneta", "$name uses Agneta", asks)
            if (asks) continue
            screen.text("$name still uses its own password manager. In its settings choose \"Autofill services\", then \"Autofill using another service\", and let it start again.")
            screen.button("Open the settings of $name") { open(Apps.settingsOf(this, browser)) }
        }
        step(number, "Try it", "", null)
        screen.text("Open a page or an app where you sign in and tap the box for the user name or the password. Tap \"Agneta\" below it and use your fingerprint or face.")
        screen.text("In an app, the first time you search for the login yourself. Agneta remembers it for that app.")
        screen.button("Done") { finish() }
    }

    /** A step that is done says so, and not what to do. */
    private fun step(number: Int, text: String, whenDone: String, done: Boolean?) = screen.step(if (done == true) "✓  $whenDone" else "$number.  $text")

    private fun open(choices: List<Intent>) {
        if (choices.none { runCatching { startActivity(it) }.isSuccess }) Toast.makeText(this, "These settings cannot be opened from here.", Toast.LENGTH_LONG).show()
    }

    companion object {
        fun isOn(activity: Activity) = activity.getSystemService(AutofillManager::class.java)?.hasEnabledAutofillServices() == true
        fun isPossible(activity: Activity) = activity.getSystemService(AutofillManager::class.java)?.isAutofillSupported == true
    }
}
