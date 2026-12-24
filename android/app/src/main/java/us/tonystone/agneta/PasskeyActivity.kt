package us.tonystone.agneta

import android.annotation.TargetApi
import android.app.Activity
import android.content.Intent
import android.credentials.CreateCredentialException
import android.credentials.CreateCredentialResponse
import android.credentials.Credential
import android.credentials.GetCredentialException
import android.credentials.GetCredentialResponse
import android.os.Bundle
import android.service.credentials.BeginGetCredentialRequest
import android.service.credentials.CreateCredentialRequest
import android.service.credentials.CredentialProviderService
import android.service.credentials.GetCredentialRequest
import android.widget.LinearLayout
import org.json.JSONObject

/**
 * Opens the vault for what Android asked of PasskeyService: a new passkey, a
 * sign-in with one, or the list of those that fit. Unlocking it is the check
 * that the owner is the one who asks.
 */
@TargetApi(34)
class PasskeyActivity : OpenActivity() {
    private val task by lazy { intent.getStringExtra("task") ?: "" }
    private var isDone = false
    private var isWorking = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        setResult(Activity.RESULT_CANCELED)
    }

    override fun noVault() = finish()

    override fun update() = Unit

    override fun show() {
        if (isFinishing || isDone) return
        if (Vault.entries == null) return showLocked("")
        root.removeAllViews()
        val screen = Screen(this)
        root.addView(screen.view, LinearLayout.LayoutParams(MATCH, MATCH))
        screen.title("Agneta")
        screen.text(if (task == "create") "Saving the passkey..." else "Signing in...")
        if (isWorking) return
        isWorking = true
        runCatching {
            when (task) {
                "unlock" -> offer()
                "get" -> signIn()
                "create" -> create()
                else -> finish()
            }
        }.onFailure { fail(it.message ?: "That did not work. Try again.") }
    }

    private fun finishWith(result: Intent) {
        isDone = true
        setResult(Activity.RESULT_OK, result)
        finish()
    }

    private fun fail(problem: String, type: String = if (task == "create") Passkeys.CREATE_UNKNOWN else Passkeys.GET_UNKNOWN) = finishWith(Intent().apply {
        if (task == "create") putExtra(CredentialProviderService.EXTRA_CREATE_CREDENTIAL_EXCEPTION, CreateCredentialException(type, problem))
        else putExtra(CredentialProviderService.EXTRA_GET_CREDENTIAL_EXCEPTION, GetCredentialException(type, problem))
    })

    /** The vault was locked when Android asked what fits. */
    private fun offer() {
        val request = intent.getParcelableExtra(CredentialProviderService.EXTRA_BEGIN_GET_CREDENTIAL_REQUEST, BeginGetCredentialRequest::class.java)
            ?: return fail("The passkey request was empty. Try again from the site.")
        finishWith(Intent().putExtra(CredentialProviderService.EXTRA_BEGIN_GET_CREDENTIAL_RESPONSE, PasskeyService.offers(this, request)))
    }

    private fun signIn() {
        val request = intent.getParcelableExtra(CredentialProviderService.EXTRA_GET_CREDENTIAL_REQUEST, GetCredentialRequest::class.java)
            ?: return fail("The passkey request was empty. Try again from the site.")
        val option = request.credentialOptions.firstOrNull { it.type == Passkeys.TYPE } ?: return fail("The passkey request was empty. Try again from the site.")
        val asker = Passkeys.askerOf(this, request.callingAppInfo) ?: return fail("Agneta does not know the browser that asks.")
        val json = JSONObject(Passkeys.requestJson(option.credentialRetrievalData) ?: return fail("The passkey request was empty. Try again from the site."))
        val entry = Vault.entries?.find { it.id == intent.getStringExtra("entry") } ?: return fail("The login is no longer there.")
        val site = Passkeys.siteOf(entry.passkey)
        if (site != Passkeys.siteOf(json, asker) || !Passkeys.mayUse(asker, site)) return fail("This passkey is for another site.")
        val clientData = Passkeys.clientData("webauthn.get", json.getString("challenge"), asker)
        // a browser of the list builds its own
        val hash = option.credentialRetrievalData.getByteArray(Passkeys.CLIENT_DATA_HASH) ?: Crypto.sha256(clientData)
        val signed = Vault.signWithPasskey(entry.passkey, hash, true)
        val answer = Bundle().apply { putString(Passkeys.AUTHENTICATION_JSON, Passkeys.assertion(signed, clientData)) }
        finishWith(Intent().putExtra(CredentialProviderService.EXTRA_GET_CREDENTIAL_RESPONSE, GetCredentialResponse(Credential(Passkeys.TYPE, answer))))
    }

    private fun create() {
        val request = intent.getParcelableExtra(CredentialProviderService.EXTRA_CREATE_CREDENTIAL_REQUEST, CreateCredentialRequest::class.java)
            ?: return fail("The passkey request was empty. Try again from the site.")
        if (request.type != Passkeys.TYPE) return fail("Agneta can save passkeys here, not other sign-in keys.")
        val asker = Passkeys.askerOf(this, request.callingAppInfo) ?: return fail("Agneta does not know the browser that asks.")
        val json = JSONObject(Passkeys.requestJson(request.data) ?: return fail("The passkey request was empty. Try again from the site."))
        val site = Passkeys.siteOf(json, asker) ?: return fail("The site gave no name.")
        if (!Passkeys.mayUse(asker, site)) return fail("The page may not make passkeys for $site.")
        val excluded = Passkeys.ids(json.optJSONArray("excludeCredentials"))
        if (excluded.isNotEmpty() && Passkeys.fitting(site, excluded).isNotEmpty()) return fail("Agneta has a passkey for this account already.", Passkeys.EXISTS)
        val user = json.getJSONObject("user")
        val userName = user.optString("name").ifEmpty { user.optString("displayName") }
        val algorithms = json.optJSONArray("pubKeyCredParams")?.let { a -> (0 until a.length()).map { a.getJSONObject(it).optInt("alg") } } ?: listOf(-7)
        val made = Vault.newPasskey(site, Passkeys.fromBase64Url(user.getString("id")), algorithms, true)
        val clientData = Passkeys.clientData("webauthn.create", json.getString("challenge"), asker)
        // a login of the site with this user and no passkey yet takes it
        val login = Vault.entries?.firstOrNull { it.isLogin && it.passkey == "" && userName != "" && it.user.equals(userName, true) &&
            Vault.siteScore("https://$site", it.url) > 0 }
        val change = if (login != null) JSONObject().put("id", login.id).put("passkey", made[0])
        else JSONObject().put("new", true).put("id", Vault.newId()).put("kind", Kind.Login.key)
            .put("name", json.optJSONObject("rp")?.optString("name")?.ifEmpty { null } ?: site).put("url", "https://$site")
            .put("username", userName).put("passkey", made[0])
        Vault.change(this, change) { problem ->
            if (problem != null) return@change fail("The passkey was not saved. $problem")
            val answer = Bundle().apply { putString(Passkeys.REGISTRATION_JSON, Passkeys.registration(made, clientData)) }
            finishWith(Intent().putExtra(CredentialProviderService.EXTRA_CREATE_CREDENTIAL_RESPONSE, CreateCredentialResponse(answer)))
        }
    }
}
