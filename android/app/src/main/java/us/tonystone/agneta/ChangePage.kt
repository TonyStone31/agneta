package us.tonystone.agneta

import android.content.Context
import android.net.Uri
import org.json.JSONObject

/** Where a site lets its password be changed, as applepages.pas finds it, from the list on the phone. */
object ChangePage {
    private var pages: JSONObject? = null

    private fun pages(context: Context) = pages ?: runCatching {
        JSONObject(context.assets.open("change-password-URLs.json").bufferedReader().use { it.readText() })
    }.getOrDefault(JSONObject()).also { pages = it }

    /** The page from Apple's list, or else the address the standard names for it. Null without a website. */
    fun of(context: Context, url: String): Uri? {
        val host = webAddress(url)?.host?.lowercase() ?: return null
        var name = host
        // login.example.com, then example.com, but never a lone com
        while ('.' in name) {
            val page = pages(context).optString(name)
            if (page.startsWith("https://")) return Uri.parse(page)
            name = name.substringAfter('.')
        }
        return Uri.parse("https://$host/.well-known/change-password")
    }
}
