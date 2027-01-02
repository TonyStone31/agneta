package us.tonystone.agneta

import android.content.Context

/** What is chosen on this phone alone; the computers do not get it. */
object Choices {
    val LOCK_MINUTES = listOf(1, 2, 5, 10, 30)
    val AUDIT_YEARS = listOf(1, 2, 3, 5, 10, 0)
    val CLIP_SECONDS = listOf(15, 30, 60, 120, 300)

    private fun prefs(context: Context) = context.getSharedPreferences("choices", Context.MODE_PRIVATE)

    /** How long the vault stays open out of sight. */
    fun lockMinutes(context: Context) = prefs(context).getInt("lockminutes", 1)
    /** How long a copied password stays on the clipboard. */
    fun clipSeconds(context: Context) = prefs(context).getInt("clipseconds", 60)

    /** A password older than this deserves a change; 0 for never. */
    fun auditYears(context: Context) = prefs(context).getInt("audityears", 2)
    fun setAuditYears(context: Context, years: Int) = prefs(context).edit().putInt("audityears", years).apply()

    fun recipe(context: Context) = prefs(context).run { Recipe(getInt("makelength", 20), getInt("makeboxes", Recipe.ALL), getString("makesymbols", null) ?: Recipe.SYMBOL_SET) }
    fun setRecipe(context: Context, recipe: Recipe) =
        prefs(context).edit().putInt("makelength", recipe.length).putInt("makeboxes", recipe.boxes).putString("makesymbols", recipe.symbols).apply()

    fun setLockMinutes(context: Context, minutes: Int) {
        prefs(context).edit().putInt("lockminutes", minutes).apply()
        Vault.lockAfter = minutes * 60_000L
    }

    fun setClipSeconds(context: Context, seconds: Int) = prefs(context).edit().putInt("clipseconds", seconds).apply()

    /** What the question about unlock requests was last asked for, or "". */
    fun alertAsked(context: Context) = prefs(context).getString("alertasked", "")!!
    fun setAlertAsked(context: Context, what: String) = prefs(context).edit().putString("alertasked", what).apply()

    /** Before the vault can be opened. */
    fun load(context: Context) {
        Vault.lockAfter = lockMinutes(context) * 60_000L
    }

    fun minutes(n: Int) = if (n == 1) "1 minute" else "$n minutes"
    fun seconds(n: Int) = if (n % 60 == 0) minutes(n / 60) else "$n seconds"
}
