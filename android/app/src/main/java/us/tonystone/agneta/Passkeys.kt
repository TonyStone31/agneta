package us.tonystone.agneta

import android.annotation.TargetApi
import android.app.PendingIntent
import android.app.slice.Slice
import android.app.slice.SliceSpec
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.credentials.CredentialManager
import android.os.Build
import android.provider.Settings
import android.graphics.drawable.Icon
import android.net.Uri
import android.os.Bundle
import android.service.credentials.Action
import android.service.credentials.BeginGetCredentialOption
import android.service.credentials.CallingAppInfo
import android.service.credentials.CreateEntry
import android.service.credentials.CredentialEntry
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject

/**
 * What passkeys need besides the bytes, which passkeys.pas makes: who asks,
 * which entries fit, the JSON of WebAuthn, and the form Android's screens
 * read the offers in.
 */
@TargetApi(34)
object Passkeys {
    /** The kind of credential, and the names in the bundles, as Android's screens and Jetpack's library use them. */
    const val TYPE = "androidx.credentials.TYPE_PUBLIC_KEY_CREDENTIAL"
    const val REQUEST_JSON = "androidx.credentials.BUNDLE_KEY_REQUEST_JSON"
    const val CLIENT_DATA_HASH = "androidx.credentials.BUNDLE_KEY_CLIENT_DATA_HASH"
    const val REGISTRATION_JSON = "androidx.credentials.BUNDLE_KEY_REGISTRATION_RESPONSE_JSON"
    const val AUTHENTICATION_JSON = "androidx.credentials.BUNDLE_KEY_AUTHENTICATION_RESPONSE_JSON"
    const val CREATE_UNKNOWN = "android.credentials.CreateCredentialException.TYPE_UNKNOWN"
    const val GET_UNKNOWN = "android.credentials.GetCredentialException.TYPE_UNKNOWN"
    /** A site's own list says Agneta has this account already. */
    const val EXISTS = "androidx.credentials.TYPE_CREATE_PUBLIC_KEY_CREDENTIAL_DOM_EXCEPTION/androidx.credentials.TYPE_INVALID_STATE_ERROR"

    /** The one who asks: a web page in a browser, or an app. */
    class Asker(val origin: String, val host: String?, val app: String?)

    fun base64Url(data: ByteArray): String = Base64.encodeToString(data, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)
    fun fromBase64Url(text: String): ByteArray = Base64.decode(text, Base64.URL_SAFE or Base64.NO_PADDING or Base64.NO_WRAP)

    /** Package name to the SHA-256 of the certificates it may be signed with: the browsers of Google Password Manager's list. */
    private var browsers: Map<String, Set<String>>? = null

    private fun browsers(context: Context) = browsers ?: context.assets.open("browsers.json").use { JSONObject(String(it.readBytes())) }
        .getJSONArray("apps").let { apps ->
            (0 until apps.length()).map { apps.getJSONObject(it) }.filter { it.optString("type") == "android" }.map { it.getJSONObject("info") }
                .associate { info ->
                    val signatures = info.getJSONArray("signatures")
                    info.getString("package_name") to (0 until signatures.length()).map { signatures.getJSONObject(it).getString("cert_fingerprint_sha256").replace(":", "").lowercase() }.toSet()
                }
        }.also { browsers = it }

    private fun hex(data: ByteArray) = data.joinToString("") { "%02x".format(it) }

    /**
     * A browser of the list says which page asks. Any other app is itself the
     * one who asks, known by its signature, and the site's server decides
     * whether it trusts that app. Null for an app that claims a page but is no
     * browser of the list, or one signed by more than one.
     */
    fun askerOf(context: Context, app: CallingAppInfo): Asker? {
        val signers = app.signingInfo.apkContentsSigners
        if (signers.size != 1) return null
        val page = app.origin
        if (page != null) {
            if (hex(Crypto.sha256(signers[0].toByteArray())) !in (browsers(context)[app.packageName] ?: emptySet())) return null
            val uri = Uri.parse(page)
            if (uri.scheme != "https" || uri.host.isNullOrEmpty()) return null
            return Asker(page.trimEnd('/'), uri.host!!.lowercase(), null)
        }
        return Asker("android:apk-key-hash:" + base64Url(Crypto.sha256(signers[0].toByteArray())), null, app.packageName)
    }

    /** Whether one who asks may use passkeys of site. An app may ask for any; its server checks the app. */
    fun mayUse(asker: Asker, site: String) = asker.host == null || Vault.passkeyFitsHost(site, asker.host)

    fun siteOf(line: String) = line.substringBefore(' ')
    fun idOf(line: String) = line.split(' ').getOrElse(1) { "" }

    /** The logins with a passkey for site, the ones the site named only when it named some. */
    fun fitting(site: String, allowed: List<String>): List<Entry> =
        (Vault.entries ?: emptyList()).filter { it.passkey != "" && siteOf(it.passkey) == site && (allowed.isEmpty() || idOf(it.passkey) in allowed) }

    /** The IDs of a list of credentials in a request. */
    fun ids(list: JSONArray?) = list?.let { a -> (0 until a.length()).map { a.getJSONObject(it).optString("id") } } ?: emptyList()

    /** The site of a request: the one it names, or the host of the page. */
    fun siteOf(request: JSONObject, asker: Asker): String? =
        request.optString("rpId").ifEmpty { request.optJSONObject("rp")?.optString("id") ?: "" }.ifEmpty { asker.host ?: "" }.lowercase().ifEmpty { null }

    fun clientData(type: String, challenge: String, asker: Asker): ByteArray = JSONObject().apply {
        put("type", type)
        put("challenge", challenge)
        put("origin", asker.origin)
        if (asker.app != null) put("androidPackageName", asker.app) else put("crossOrigin", false)
    }.toString().toByteArray()

    /** The answer to a request for a new passkey. Its lines are those of Vault.newPasskey. */
    fun registration(made: List<String>, clientData: ByteArray): String = JSONObject().apply {
        put("id", made[1])
        put("rawId", made[1])
        put("type", "public-key")
        put("authenticatorAttachment", "platform")
        put("response", JSONObject().apply {
            put("clientDataJSON", base64Url(clientData))
            put("authenticatorData", made[2])
            put("attestationObject", made[3])
            put("publicKey", made[4])
            put("publicKeyAlgorithm", made[5].toInt())
            put("transports", JSONArray(listOf("internal", "hybrid")))
        })
        put("clientExtensionResults", JSONObject().put("credProps", JSONObject().put("rk", true)))
    }.toString()

    /** The answer to a request to sign in. Its lines are those of Vault.signWithPasskey. */
    fun assertion(signed: List<String>, clientData: ByteArray): String = JSONObject().apply {
        put("id", signed[1])
        put("rawId", signed[1])
        put("type", "public-key")
        put("authenticatorAttachment", "platform")
        put("response", JSONObject().apply {
            put("clientDataJSON", base64Url(clientData))
            put("authenticatorData", signed[3])
            put("signature", signed[4])
            put("userHandle", signed[2])
        })
        put("clientExtensionResults", JSONObject())
    }.toString()

    // The offers, as slices with the hints Android's screens look for.

    private const val ENTRY = "androidx.credentials.provider.credentialEntry."
    private const val CREATE = "androidx.credentials.provider.createEntry."
    private const val UNLOCK = "androidx.credentials.provider.authenticationAction."

    private fun Slice.Builder.text(text: CharSequence, hint: String) = addText(text, null, listOf(hint))
    private fun Slice.Builder.opens(intent: PendingIntent, hint: String) =
        addAction(intent, Slice.Builder(this).addHints(listOf(hint)).build(), null)

    /** A passkey to sign in with. Android's screen leaves out one without a picture. */
    fun offer(context: Context, option: BeginGetCredentialOption, user: String, name: String, intent: PendingIntent) = CredentialEntry(option,
        Slice.Builder(Uri.EMPTY, SliceSpec(TYPE, 1))
            .text("Passkey", ENTRY + "SLICE_HINT_TYPE_DISPLAY_NAME")
            .text(user, ENTRY + "SLICE_HINT_USER_NAME")
            .text(name, ENTRY + "SLICE_HINT_CREDENTIAL_TYPE_DISPLAY_NAME")
            .text("false", ENTRY + "SLICE_HINT_AUTO_ALLOWED")
            .text(option.id, ENTRY + "SLICE_HINT_OPTION_ID")
            .addIcon(Icon.createWithResource(context, R.mipmap.ic_launcher), null, listOf(ENTRY + "SLICE_HINT_PROFILE_ICON"))
            .text("false", ENTRY + "SLICE_HINT_IS_DEFAULT_ICON_PREFERRED")
            .opens(intent, ENTRY + "SLICE_HINT_PENDING_INTENT").build())

    /** Agneta as a place for a new passkey. */
    fun place(intent: PendingIntent) = CreateEntry(
        Slice.Builder(Uri.EMPTY, SliceSpec("CreateEntry", 1))
            .text("Agneta", CREATE + "SLICE_HINT_USER_PROVIDER_ACCOUNT_NAME")
            .opens(intent, CREATE + "SLICE_HINT_PENDING_INTENT")
            .text("false", CREATE + "SLICE_HINT_AUTO_SELECT_ALLOWED").build())

    /** For a locked vault: open it to see what fits. */
    fun unlock(intent: PendingIntent) = Action(
        Slice.Builder(Uri.EMPTY, SliceSpec("AuthenticationAction", 1))
            .opens(intent, UNLOCK + "SLICE_HINT_PENDING_INTENT")
            .text("Agneta", UNLOCK + "SLICE_HINT_TITLE").build())

    fun requestJson(data: Bundle) = data.getString(REQUEST_JSON)

    /** Android has a place for passkeys of other apps from 14 on. */
    fun isPossible() = Build.VERSION.SDK_INT >= 34

    fun isOn(context: Context) = isPossible() &&
        context.getSystemService(CredentialManager::class.java)?.isEnabledCredentialProviderService(ComponentName(context, PasskeyService::class.java)) == true

    /** Where Agneta is turned on as a place for passkeys. */
    fun openSettings(context: Context) {
        for (intent in listOf(Intent(Settings.ACTION_CREDENTIAL_PROVIDER, Uri.parse("package:${context.packageName}")), Intent(Settings.ACTION_SETTINGS)))
            if (runCatching { context.startActivity(intent) }.isSuccess) return
    }
}
