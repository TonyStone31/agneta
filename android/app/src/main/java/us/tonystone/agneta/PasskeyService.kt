package us.tonystone.agneta

import android.annotation.TargetApi
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.credentials.ClearCredentialStateException
import android.credentials.CreateCredentialException
import android.credentials.GetCredentialException
import android.os.CancellationSignal
import android.os.OutcomeReceiver
import android.service.credentials.BeginCreateCredentialRequest
import android.service.credentials.BeginCreateCredentialResponse
import android.service.credentials.BeginGetCredentialRequest
import android.service.credentials.BeginGetCredentialResponse
import android.service.credentials.ClearCredentialStateRequest
import android.service.credentials.CredentialProviderService
import org.json.JSONObject

/**
 * Agneta among the places Android keeps passkeys in, from Android 14 on. Android
 * asks here what Agneta could offer and shows it with the offers of the others;
 * what is tapped opens PasskeyActivity, which does the work.
 */
@TargetApi(34)
class PasskeyService : CredentialProviderService() {
    override fun onBeginCreateCredential(request: BeginCreateCredentialRequest, cancellationSignal: CancellationSignal,
                                         callback: OutcomeReceiver<BeginCreateCredentialResponse, CreateCredentialException>) {
        if (request.type != Passkeys.TYPE || !Vault.exists(this))
            return callback.onError(CreateCredentialException(CreateCredentialException.TYPE_NO_CREATE_OPTIONS, "Agneta saves passkeys only, and only when your passwords are kept on this phone."))
        callback.onResult(BeginCreateCredentialResponse.Builder().addCreateEntry(Passkeys.place(pending(this, "create"))).build())
    }

    override fun onBeginGetCredential(request: BeginGetCredentialRequest, cancellationSignal: CancellationSignal,
                                      callback: OutcomeReceiver<BeginGetCredentialResponse, GetCredentialException>) {
        if (request.beginGetCredentialOptions.none { it.type == Passkeys.TYPE } || !Vault.exists(this))
            return callback.onResult(BeginGetCredentialResponse.Builder().build())
        // what fits is only known with the vault open
        if (Vault.entries == null) return callback.onResult(BeginGetCredentialResponse.Builder().addAuthenticationAction(Passkeys.unlock(pending(this, "unlock"))).build())
        callback.onResult(offers(this, request))
    }

    override fun onClearCredentialState(request: ClearCredentialStateRequest, cancellationSignal: CancellationSignal,
                                        callback: OutcomeReceiver<Void, ClearCredentialStateException>) = callback.onResult(null)

    companion object {
        private var requests = 0

        private fun pending(context: Context, task: String, entry: String? = null): PendingIntent =
            PendingIntent.getActivity(context, ++requests, Intent(context, PasskeyActivity::class.java).putExtra("task", task).putExtra("entry", entry),
                // Android adds the request to it
                PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)

        /** The passkeys that fit, with the vault open. */
        fun offers(context: Context, request: BeginGetCredentialRequest): BeginGetCredentialResponse {
            val answer = BeginGetCredentialResponse.Builder()
            val asker = request.callingAppInfo?.let { Passkeys.askerOf(context, it) } ?: return answer.build()
            for (option in request.beginGetCredentialOptions.filter { it.type == Passkeys.TYPE }) {
                val json = Passkeys.requestJson(option.candidateQueryData)?.let { runCatching { JSONObject(it) }.getOrNull() } ?: continue
                val site = Passkeys.siteOf(json, asker) ?: continue
                if (!Passkeys.mayUse(asker, site)) continue
                for (entry in Passkeys.fitting(site, Passkeys.ids(json.optJSONArray("allowCredentials"))))
                    answer.addCredentialEntry(Passkeys.offer(context, option, entry.user.ifEmpty { entry.title }, entry.title, pending(context, "get", entry.id)))
            }
            return answer.build()
        }
    }
}
