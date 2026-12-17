package us.tonystone.agneta

import android.app.assist.AssistStructure
import android.text.InputType
import android.view.View
import android.view.autofill.AutofillId

/**
 * The boxes of a login in what Android shows of a screen. site is the page
 * they are on, as "https://host", or empty in an app. A page inside an app can
 * come without an address; isPage tells. Only boxes of one page are in it: a
 * page can have a frame with another one in it.
 */
class Form(val site: String, val isPage: Boolean, val user: Box?, val password: Box?, val fresh: List<Box>, val code: Box?) {
    class Box(val id: AutofillId, val text: String)

    val isLogin get() = user != null || password != null || fresh.isNotEmpty() || code != null
    /** A box for a password that does not exist yet, and none for an old one. */
    val isSignUp get() = fresh.isNotEmpty() && password == null
    val all get() = listOfNotNull(user, password, code) + fresh

    private enum class Kind { USER, PASSWORD, FRESH, CODE, TEXT }
    private class Found(val box: Box, val site: String, val focused: Boolean, var kind: Kind, val words: String, val isPage: Boolean, val isSure: Boolean)

    companion object {
        private val CODE = Regex("otp|2fa|mfa|one.?time|verif.*code|auth.*code|passcode|tan\\b|\\bcode\\b")
        private val OTHER_CODE = Regex("promo|coupon|discount|voucher|gift|zip|post|country|area|refer|invit")
        private val USER = Regex("user|login|log.?in|e.?mail|account|\\bid\\b")
        private val NOT_USER = Regex("search|query|coupon|first.?name|last.?name|full.?name|city|street|zip|subject|message|comment")
        private val CARD = Regex("cvv|cvc|card|iban|routing")
        private val OLD = Regex("old|current|exist")
        private val AGAIN = Regex("confirm|repeat|again|re.?type|re.?enter|verify|password.?2")
        private val NEW = Regex("new|create|choose")

        fun read(structure: AssistStructure, focus: AutofillId?): Form {
            val found = mutableListOf<Found>()
            fun walk(node: AssistStructure.ViewNode, above: String, pageAbove: Boolean) {
                val domain = node.webDomain
                val inPage = pageAbove || domain != null || node.htmlInfo != null
                val site = if (domain.isNullOrEmpty()) above else (node.webScheme?.let { "$it://" } ?: "") + domain
                kindOf(node)?.let { (kind, words, isSure) ->
                    val text = node.autofillValue?.takeIf { it.isText }?.textValue ?: node.text ?: ""
                    found += Found(Box(node.autofillId!!, text.toString()), site, if (focus != null) node.autofillId == focus else node.isFocused, kind, words, inPage, isSure)
                }
                for (i in 0 until node.childCount) walk(node.getChildAt(i), site, inPage)
            }
            for (i in 0 until structure.windowNodeCount) walk(structure.getWindowNodeAt(i).rootViewNode, "", false)
            val site = (found.find { it.focused } ?: found.find { it.kind == Kind.PASSWORD || it.kind == Kind.FRESH } ?: found.find { it.kind != Kind.TEXT })?.site ?: ""
            return sort(site, found.filter { it.site == site })
        }

        private fun sort(site: String, boxes: List<Found>): Form {
            val passwords = boxes.filter { it.kind == Kind.PASSWORD }
            for (box in passwords) if (!box.isSure && !OLD.containsMatchIn(box.words) && (AGAIN.containsMatchIn(box.words) || NEW.containsMatchIn(box.words))) box.kind = Kind.FRESH
            // one to repeat it stands behind the one for a new password, whatever that is called
            val plain = passwords.filter { it.kind == Kind.PASSWORD }
            if (plain.size > 1) plain.drop(1).forEach { if (!it.isSure) it.kind = Kind.FRESH }
            val fresh = boxes.filter { it.kind == Kind.FRESH }
            if (plain.isNotEmpty() && !plain[0].isSure && fresh.size == 1 && AGAIN.containsMatchIn(fresh[0].words) && !OLD.containsMatchIn(plain[0].words)) plain[0].kind = Kind.FRESH
            val firstPassword = boxes.indexOfFirst { it.kind == Kind.PASSWORD || it.kind == Kind.FRESH }
            val before = if (firstPassword >= 0) boxes.take(firstPassword) else boxes
            val user = before.lastOrNull { it.kind == Kind.USER }
                ?: boxes.find { it.kind == Kind.USER }
                ?: (if (firstPassword >= 0) before.lastOrNull { it.kind == Kind.TEXT && !NOT_USER.containsMatchIn(it.words) } else null)
            return Form(site, boxes.any { it.isPage }, user?.box, boxes.find { it.kind == Kind.PASSWORD }?.box, boxes.filter { it.kind == Kind.FRESH }.map { it.box },
                boxes.find { it.kind == Kind.CODE }?.box)
        }

        /** Null for what is no box to type in, or one for something else. True when the page says that it is for the password there is. */
        private fun kindOf(node: AssistStructure.ViewNode): Triple<Kind, String, Boolean>? {
            if (node.autofillId == null || node.autofillType != View.AUTOFILL_TYPE_TEXT || node.visibility != View.VISIBLE || !node.isEnabled) return null
            val html = node.htmlInfo?.attributes?.associate { (it.first ?: "").lowercase() to (it.second ?: "").lowercase() } ?: emptyMap()
            val hints = (node.autofillHints?.toList() ?: emptyList()).plus(html["autocomplete"]?.split(' ') ?: emptyList()).map { it.lowercase().replace("-", "") }
            val words = listOf(node.idEntry, node.hint, html["name"], html["id"], html["label"], html["placeholder"], html["aria-label"]).filterNotNull().joinToString(" ").lowercase()
            val type = html["type"]
            fun hinted(vararg names: String) = hints.any { it in names }
            val isWords = node.inputType and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_TEXT
            val variation = node.inputType and InputType.TYPE_MASK_VARIATION
            val hidden = type == "password" || type == null && (
                isWords && (variation == InputType.TYPE_TEXT_VARIATION_PASSWORD || variation == InputType.TYPE_TEXT_VARIATION_WEB_PASSWORD ||
                    variation == InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD && "pass" in words) ||
                node.inputType and InputType.TYPE_MASK_CLASS == InputType.TYPE_CLASS_NUMBER && variation == InputType.TYPE_NUMBER_VARIATION_PASSWORD)
            val kind = when {
                type != null && type !in listOf("", "text", "email", "tel", "number", "password") -> return null
                hints.any { it.startsWith("cc") || it.startsWith("creditcard") } ||
                    CARD.containsMatchIn(words) && (hidden || !hinted("username") && !USER.containsMatchIn(words)) -> return null
                hinted("newpassword") -> Kind.FRESH
                hinted("onetimecode", "smsotpcode", "2fappotpcode", "2faappotpcode", "emailotpcode") -> Kind.CODE
                hinted("password", "currentpassword") -> Kind.PASSWORD
                CODE.containsMatchIn(words) && !OTHER_CODE.containsMatchIn(words) && "pass" !in words.replace("passcode", "") -> Kind.CODE
                hidden -> Kind.PASSWORD
                hinted("username", "newusername", "email", "emailaddress") -> Kind.USER
                NOT_USER.containsMatchIn(words) -> Kind.TEXT
                type == "email" || USER.containsMatchIn(words) || isWords && (variation == InputType.TYPE_TEXT_VARIATION_EMAIL_ADDRESS || variation == InputType.TYPE_TEXT_VARIATION_WEB_EMAIL_ADDRESS) -> Kind.USER
                else -> Kind.TEXT
            }
            return Triple(kind, words, hinted("currentpassword"))
        }
    }
}
