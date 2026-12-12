package dev.tokentitans.fillyyy

import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.inputmethodservice.InputMethodService
import android.os.Build
import android.text.InputType
import android.view.View
import android.view.WindowInsets
import android.view.inputmethod.EditorInfo
import android.widget.Button
import android.widget.FrameLayout
import android.widget.GridLayout

/**
 * The Filly keyboard. Wispr Flow shows its dictation button only while a keyboard is on screen,
 * so this keyboard is a small blank strip: Wispr sees a keyboard, the person sees the form and chat.
 * - Text fields: nothing on the strip.
 * - Number fields (the private keypad step): a small digit pad, so typing numbers still works.
 */
class FillyyyKeyboard : InputMethodService() {
    private val indigo = Color.parseColor("#2F7D70")
    private val bar = Color.parseColor("#F6F3F0")

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    override fun onCreateInputView(): View = stripView()

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        val cls = (info?.inputType ?: 0) and InputType.TYPE_MASK_CLASS
        val numeric = cls == InputType.TYPE_CLASS_NUMBER || cls == InputType.TYPE_CLASS_PHONE
        setInputView(if (numeric) digitPad(info) else stripView())
    }

    // Never take the whole screen in landscape
    override fun onEvaluateFullscreenMode() = false

    private fun action(info: EditorInfo?): Int = (info?.imeOptions ?: 0) and EditorInfo.IME_MASK_ACTION

    private fun pressAction(info: EditorInfo?) {
        val ic = currentInputConnection ?: return
        val a = action(info)
        if (a == EditorInfo.IME_ACTION_NONE || a == EditorInfo.IME_ACTION_UNSPECIFIED) ic.commitText("\n", 1)
        else ic.performEditorAction(a)
    }

    private fun pill(text: String, filled: Boolean, onTap: () -> Unit) = Button(this).apply {
        this.text = text
        isAllCaps = false
        textSize = 15f
        setTypeface(typeface, Typeface.BOLD)
        setTextColor(if (filled) Color.WHITE else indigo)
        background = GradientDrawable().apply {
            cornerRadius = dp(18).toFloat()
            setColor(if (filled) indigo else Color.WHITE)
            if (!filled) setStroke(dp(1), indigo)
        }
        minHeight = 0; minimumHeight = 0
        setPadding(dp(16), 0, dp(16), 0)
        setOnClickListener { onTap() }
    }

    // A blank white strip, the smallest keyboard that still counts as one for Wispr Flow. The app has
    // its own Send button; the phone's keyboard icon in the navigation bar switches keyboards.
    private fun stripView(): View = FrameLayout(this).apply {
        setBackgroundColor(Color.WHITE)
        addView(View(context), FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, dp(1)))
    }.also { aboveNavigationBar(it) }

    /** Android 15+ draws the keyboard behind the phone's navigation buttons: keep our keys above them */
    private fun aboveNavigationBar(view: View) {
        val base = view.paddingBottom
        view.setOnApplyWindowInsetsListener { v, insets ->
            @Suppress("DEPRECATION")
            val bottom = if (Build.VERSION.SDK_INT >= 30) insets.getInsets(WindowInsets.Type.navigationBars()).bottom
                else insets.systemWindowInsetBottom
            v.setPadding(v.paddingLeft, v.paddingTop, v.paddingRight, base + bottom)
            insets
        }
        view.addOnAttachStateChangeListener(object : View.OnAttachStateChangeListener {
            override fun onViewAttachedToWindow(v: View) = v.requestApplyInsets()
            override fun onViewDetachedFromWindow(v: View) {}
        })
    }

    private fun digitPad(info: EditorInfo?): View {
        val grid = GridLayout(this).apply {
            columnCount = 3
            setBackgroundColor(bar)
            setPadding(dp(6), dp(6), dp(6), dp(6))
        }
        val keys = listOf("1", "2", "3", "4", "5", "6", "7", "8", "9", "⌫", "0", "✓")
        for (k in keys) {
            val b = pill(k, k == "✓") {
                val ic = currentInputConnection ?: return@pill
                when (k) {
                    "⌫" -> ic.deleteSurroundingText(1, 0)
                    "✓" -> pressAction(info)
                    else -> ic.commitText(k, 1)
                }
            }.apply { textSize = 22f }
            grid.addView(b, GridLayout.LayoutParams(GridLayout.spec(GridLayout.UNDEFINED, 1f), GridLayout.spec(GridLayout.UNDEFINED, 1f)).apply {
                width = 0; height = dp(48); setMargins(dp(4), dp(4), dp(4), dp(4))
            })
        }
        aboveNavigationBar(grid)
        return grid
    }
}
