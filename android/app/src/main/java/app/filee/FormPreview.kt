package app.filee

import android.graphics.BitmapFactory
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import app.filee.engine.DrawOp
import app.filee.engine.FormSkill
import app.filee.engine.Lang
import app.filee.engine.layoutAnswers
import app.filee.engine.Box as FormBox

private const val INK = 0xFF0D2A8A.toInt()   // blue pen
private const val MARK = 0x55FFD600          // highlight of the field being asked

/**
 * The form photo with the answers written on it by our own code (never AI image generation).
 * [highlight] marks where the current question's answer will go.
 */
@Composable
fun FormPreview(form: FormSkill, values: Map<String, String>, lang: Lang, modifier: Modifier = Modifier, highlight: FormBox? = null) {
    val context = LocalContext.current
    // The sample forms are SVG in the web version, which Android cannot decode: those show the answer list only.
    val bitmap = remember(form.image) {
        runCatching { context.assets.open(form.image).use { BitmapFactory.decodeStream(it) } }.getOrNull()
    }
    if (bitmap == null) {
        Text(UiText.get("noPreview", lang), modifier.padding(8.dp), style = MaterialTheme.typography.bodySmall)
        return
    }
    val image = remember(bitmap) { bitmap.asImageBitmap() }
    val ops = remember(form, values) { layoutAnswers(form, values) }
    Box(modifier.aspectRatio(bitmap.width / bitmap.height.toFloat(), matchHeightConstraintsFirst = true)) {
        Image(image, contentDescription = form.title.get(lang), modifier = Modifier.fillMaxSize(), contentScale = ContentScale.FillBounds)
        Canvas(Modifier.fillMaxSize()) { paint(ops, highlight) }
    }
}

private fun DrawScope.paint(ops: List<DrawOp>, highlight: FormBox?) {
    val w = size.width
    val h = size.height
    fun rect(b: FormBox) = RectF((b.x * w).toFloat(), (b.y * h).toFloat(), ((b.x + b.w) * w).toFloat(), ((b.y + b.h) * h).toFloat())
    fun baseline(r: RectF, p: Paint) = r.centerY() - (p.descent() + p.ascent()) / 2

    drawIntoCanvas { canvas ->
        val nc = canvas.nativeCanvas
        highlight?.let { nc.drawRect(rect(it), Paint().apply { color = MARK }) }
        for (op in ops) {
            val ink = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = INK; typeface = Typeface.DEFAULT_BOLD }
            when (op) {
                is DrawOp.Erase -> nc.drawRect(rect(op.box), Paint().apply { color = android.graphics.Color.WHITE })
                is DrawOp.Tick -> {
                    val r = rect(op.box)
                    ink.style = Paint.Style.STROKE
                    ink.strokeWidth = maxOf(2f, r.height() * 0.15f)
                    ink.strokeCap = Paint.Cap.ROUND
                    val path = Path().apply {
                        moveTo(r.left + r.width() * 0.2f, r.centerY())
                        lineTo(r.left + r.width() * 0.42f, r.bottom - r.height() * 0.2f)
                        lineTo(r.right - r.width() * 0.15f, r.top + r.height() * 0.15f)
                    }
                    nc.drawPath(path, ink)
                }
                is DrawOp.Cells -> {
                    val r = rect(op.box)
                    val cell = r.width() / op.count
                    ink.textAlign = Paint.Align.CENTER
                    ink.textSize = minOf(r.height() * 0.75f, cell * 1.1f)
                    op.text.forEachIndexed { i, ch -> nc.drawText(ch.toString(), r.left + cell * (i + 0.5f), baseline(r, ink), ink) }
                }
                is DrawOp.Fitted -> {
                    val r = rect(op.box)
                    ink.textAlign = Paint.Align.LEFT
                    ink.textSize = r.height() * 0.7f
                    val width = ink.measureText(op.text)
                    if (width > r.width() * 0.98f) ink.textSize *= r.width() * 0.98f / width
                    nc.drawText(op.text, r.left + 2f, baseline(r, ink), ink)
                }
            }
        }
    }
}
