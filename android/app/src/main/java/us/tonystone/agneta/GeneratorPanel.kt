package us.tonystone.agneta

import android.graphics.Typeface
import android.text.Editable
import android.text.InputFilter
import android.text.InputType
import android.text.TextWatcher
import android.view.Gravity
import android.view.View
import android.view.inputmethod.EditorInfo
import android.widget.CheckBox
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.SeekBar
import android.widget.TextView

/** What a new password is made of. The boxes are in the order NewPassword in agnetavault.lpr has them. */
class Recipe(var length: Int, var boxes: Int, var symbols: String) {
    operator fun get(box: Int) = boxes shr box and 1 == 1
    operator fun set(box: Int, on: Boolean) { boxes = if (on) boxes or (1 shl box) else boxes and (1 shl box).inv() }

    companion object {
        val NAMES = listOf("Uppercase letters", "Lowercase letters", "Numbers", "Symbols", "Allow the same character twice", "Leave out look-alikes (0 O o 1 i l I)")
        const val SYMBOLS = 3
        const val ALL = 63
        const val SYMBOL_SET = "!@#$%&*"
    }
}

/** A new password with the choices the computer has for it. They are kept on this phone. */
class GeneratorPanel(private val pieces: Pieces) {
    private val recipe = Choices.recipe(pieces.activity)
    private val made = pieces.label("", 17f, pieces.ink).apply { typeface = Typeface.MONOSPACE; setPadding(0, pieces.dp(8), 0, pieces.dp(8)) }
    private val length = pieces.label("", 15f, pieces.ink)
    private val more = LinearLayout(pieces.activity).apply { orientation = LinearLayout.VERTICAL; visibility = View.GONE }
    val view = LinearLayout(pieces.activity).apply {
        orientation = LinearLayout.VERTICAL
        setPadding(pieces.dp(16), pieces.dp(8), pieces.dp(16), pieces.dp(4))
        background = pieces.panel()
    }
    val password get() = made.text.toString()

    init {
        val slider = SeekBar(pieces.activity).apply { min = 4; max = 64; progress = recipe.length; minimumHeight = pieces.dp(48); contentDescription = "Length" }
        slider.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar, progress: Int, byHand: Boolean) { recipe.length = progress; make() }
            override fun onStartTrackingTouch(bar: SeekBar) = Unit
            override fun onStopTrackingTouch(bar: SeekBar) = Choices.setRecipe(pieces.activity, recipe)
        })
        add(made)
        add(length)
        add(slider)
        val which = symbolsBox()
        Recipe.NAMES.forEachIndexed { i, name ->
            more.addView(CheckBox(pieces.activity).apply {
                text = name
                textSize = 15f
                minimumHeight = pieces.dp(48)
                isChecked = recipe[i]
                setOnCheckedChangeListener { _, on ->
                    recipe[i] = on
                    if (i == Recipe.SYMBOLS) which.visibility = if (on) View.VISIBLE else View.GONE
                    changed()
                }
            })
            if (i == Recipe.SYMBOLS) more.addView(which)
        }
        button("Make another") { make() }
        val choices = button("More choices") { }
        choices.setOnClickListener {
            more.visibility = if (more.visibility == View.GONE) View.VISIBLE else View.GONE
            choices.text = if (more.visibility == View.GONE) "More choices" else "Fewer choices"
        }
        add(more)
        make()
    }

    private fun add(part: View) = view.addView(part, LinearLayout.LayoutParams(MATCH, WRAP))
    fun button(name: String, act: () -> Unit): TextView = pieces.textButton(name) { act() }.apply { gravity = Gravity.START or Gravity.CENTER_VERTICAL }.also { view.addView(it, LinearLayout.LayoutParams(WRAP, WRAP)) }

    private fun symbolsBox() = EditText(pieces.activity).apply {
        contentDescription = "Which symbols"
        setText(recipe.symbols)
        typeface = Typeface.MONOSPACE
        inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
        imeOptions = EditorInfo.IME_FLAG_NO_PERSONALIZED_LEARNING
        // others count as several characters on the way to a site
        filters += InputFilter { s, from, to, _, _, _ -> s.subSequence(from, to).filter { it in '!'..'~' } }
        visibility = if (recipe[Recipe.SYMBOLS]) View.VISIBLE else View.GONE
        addTextChangedListener(object : TextWatcher {
            override fun afterTextChanged(s: Editable) { recipe.symbols = s.toString(); changed() }
            override fun beforeTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
            override fun onTextChanged(s: CharSequence, a: Int, b: Int, c: Int) = Unit
        })
    }

    private fun changed() {
        Choices.setRecipe(pieces.activity, recipe)
        make()
    }

    fun make() {
        val password = Vault.makePassword(recipe)
        made.text = password
        length.text = when {
            password == "" -> "Choose at least one kind of character."
            password.length < recipe.length -> "Length ${recipe.length}, but there are only ${password.length} characters to choose from"
            else -> "Length ${recipe.length}. ${Vault.strengthOf(password).label}"
        }
    }
}
