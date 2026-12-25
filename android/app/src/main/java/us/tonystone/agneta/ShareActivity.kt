package us.tonystone.agneta

import android.app.Activity
import android.content.ClipData
import android.content.ComponentName
import android.content.Intent
import android.os.Bundle
import android.view.Gravity
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.Toast

/** Gives the app to somebody else: a code with the address of the page that has it, or the app's own file. Needs no open vault. */
class ShareActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val screen = Screen(this)
        setContentView(screen.view)
        screen.title("Share Agneta")
        screen.text("Point the camera of the other phone at this code. It opens a page with the app and how to install it.")
        val side = (240 * resources.displayMetrics.density).toInt()
        screen.view(FrameLayout(this).apply {
            // black on white in the dark look too, or cameras do not read it
            addView(ImageView(this@ShareActivity).apply {
                setImageResource(R.drawable.share_code_sharp)
                scaleType = ImageView.ScaleType.FIT_XY
                contentDescription = "QR code for $PAGE"
            }, FrameLayout.LayoutParams(side, side, Gravity.CENTER_HORIZONTAL))
        })
        screen.text(PAGE)
        // Google Play hands out the app in parts, and one part alone does not install
        if (!BuildConfig.PLAY) {
            screen.button("Send the app from this phone...") { send() }
            screen.text("Quick Share sends it to a phone near you, without the Internet. The other phone needs Android 12 or later, and asks whether the app may be installed.")
        }
        screen.text("Only the app is shared, nothing from your vault.")
        screen.button("Close") { finish() }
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

    private fun send() {
        runCatching {
            val uri = CopyProvider.ownApp(this)
            val send = Intent(Intent.ACTION_SEND).setType(CopyProvider.APP_TYPE)
                .putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            send.clipData = ClipData.newRawUri("", uri)
            // Agneta takes shared files too, but not itself
            startActivity(Intent.createChooser(send, "Send Agneta")
                .putExtra(Intent.EXTRA_EXCLUDE_COMPONENTS, arrayOf(ComponentName(this, MainActivity::class.java))))
        }.onFailure { Toast.makeText(this, "The app was not sent. ${it.message ?: ""}".trim(), Toast.LENGTH_LONG).show() }
    }

    private companion object {
        const val PAGE = "tonystone.us/agneta/phone"
    }
}
