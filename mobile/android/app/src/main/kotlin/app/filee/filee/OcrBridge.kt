package app.filee.filee

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.RectF
import android.os.SystemClock
import android.util.Log
import com.google.android.gms.tasks.Tasks
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.devanagari.DevanagariTextRecognizerOptions
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.FileOutputStream

/**
 * On-device text recognition (ML Kit, bundled Devanagari model, which also reads Latin letters) for reading a new
 * form: where each printed line is. Channel "filee/ocr", method recognize {path} ->
 * {width, height, ms, lines: [{text, box: [left, top, right, bottom] in pixels, words: [{text, box}]}]}.
 * gray {path} -> {width, height, pixels} (one byte a pixel, for finding the ruled lines).
 * crop {path, box: [x, y, w, h] as fractions} -> path of the cut-out, saved beside the original.
 * warp {path, corners: 8 pixel values, width, height} -> path of the straightened picture: the four corners (top-left,
 * top-right, bottom-right, bottom-left) become those of a width x height rectangle.
 * clean {path} -> path of the picture made to look like a scan: paper white, print dark, shadows and tint gone.
 */
class OcrBridge(messenger: BinaryMessenger) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val channel = MethodChannel(messenger, "filee/ocr")
    private val recognizer = TextRecognition.getClient(DevanagariTextRecognizerOptions.Builder().build())

    init {
        channel.setMethodCallHandler { call, result ->
            scope.launch {
                try {
                    val path = call.argument<String>("path")!!
                    result.success(withContext(Dispatchers.Default) {
                        when (call.method) {
                            "recognize" -> recognize(path)
                            "gray" -> gray(path)
                            "crop" -> crop(path, call.argument<List<Double>>("box")!!)
                            "clean" -> clean(path)
                            "warp" -> warp(path, call.argument<List<Double>>("corners")!!, call.argument<Double>("width")!!, call.argument<Double>("height")!!)
                            else -> throw IllegalArgumentException("unknown method ${call.method}")
                        }
                    })
                } catch (e: Exception) {
                    Log.w("FileeOcr", "recognize failed", e)
                    result.error("error", e.message ?: e.toString(), null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        recognizer.close()
        scope.cancel()
    }

    private fun box(r: Rect?) = r?.let { listOf(it.left, it.top, it.right, it.bottom) } ?: listOf(0, 0, 0, 0)

    private fun load(path: String): Bitmap = BitmapFactory.decodeFile(path) ?: throw IllegalArgumentException("cannot read $path")

    private fun gray(path: String): Map<String, Any?> {
        val bitmap = load(path)
        val w = bitmap.width
        val h = bitmap.height
        val pixels = ByteArray(w * h)
        val row = IntArray(w)
        for (y in 0 until h) {
            bitmap.getPixels(row, 0, w, 0, y, w, 1)
            for (x in 0 until w) {
                val c = row[x]
                pixels[y * w + x] = ((Color.red(c) * 299 + Color.green(c) * 587 + Color.blue(c) * 114) / 1000).toByte()
            }
        }
        return mapOf("width" to w, "height" to h, "pixels" to pixels)
    }

    private fun crop(path: String, box: List<Double>): String {
        val bitmap = load(path)
        val x = (box[0] * bitmap.width).toInt().coerceIn(0, bitmap.width - 1)
        val y = (box[1] * bitmap.height).toInt().coerceIn(0, bitmap.height - 1)
        val w = (box[2] * bitmap.width).toInt().coerceIn(1, bitmap.width - x)
        val h = (box[3] * bitmap.height).toInt().coerceIn(1, bitmap.height - y)
        val out = File(path.substringBeforeLast('.') + "-crop.jpg")
        FileOutputStream(out).use { Bitmap.createBitmap(bitmap, x, y, w, h).compress(Bitmap.CompressFormat.JPEG, 92, it) }
        return out.path
    }

    private fun warp(path: String, corners: List<Double>, width: Double, height: Double): String {
        val bitmap = load(path)
        val src = FloatArray(8) { corners[it].toFloat() }
        val w = width.toFloat()
        val h = height.toFloat()
        val matrix = Matrix()
        if (!matrix.setPolyToPoly(src, 0, floatArrayOf(0f, 0f, w, 0f, w, h, 0f, h), 0, 4)) return path
        // the whole picture goes through the same mapping, so nothing outside the corners is lost
        val all = RectF(0f, 0f, bitmap.width.toFloat(), bitmap.height.toFloat())
        matrix.mapRect(all)
        if (all.width() > bitmap.width * 1.6f || all.height() > bitmap.height * 1.6f) return path
        matrix.postTranslate(-all.left, -all.top)
        val out = Bitmap.createBitmap(all.width().toInt(), all.height().toInt(), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(out)
        canvas.drawColor(Color.WHITE)
        canvas.drawBitmap(bitmap, matrix, Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG))
        val file = File(path.substringBeforeLast('.') + "-level.jpg")
        FileOutputStream(file).use { out.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        return file.path
    }

    // Every pixel is divided by the brightness of the paper around it (the lightest thing nearby, found on a small
    // copy), then the levels are stretched so the paper is white and the print dark.
    private fun clean(path: String): String {
        val bitmap = load(path)
        val w = bitmap.width
        val h = bitmap.height
        val sw = 320.coerceAtMost(w)
        val sh = (h * sw / w).coerceAtLeast(1)
        val small = IntArray(sw * sh)
        Bitmap.createScaledBitmap(bitmap, sw, sh, true).getPixels(small, 0, sw, 0, 0, sw, sh)
        val reach = sw / 40 // wider than a logo or a heading, narrower than a shadow
        val paper = Array(3) { c ->
            val shift = 16 - 8 * c
            val channel = IntArray(sw * sh) { (small[it] shr shift) and 0xff }
            blur(lightest(channel, sw, sh, reach), sw, sh, reach)
        }
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val row = IntArray(w)
        for (y in 0 until h) {
            bitmap.getPixels(row, 0, w, 0, y, w, 1)
            val fy = (y * (sh - 1)).toFloat() / (h - 1).coerceAtLeast(1)
            val y0 = fy.toInt()
            val y1 = (y0 + 1).coerceAtMost(sh - 1)
            val ty = fy - y0
            for (x in 0 until w) {
                val fx = (x * (sw - 1)).toFloat() / (w - 1).coerceAtLeast(1)
                val x0 = fx.toInt()
                val x1 = (x0 + 1).coerceAtMost(sw - 1)
                val tx = fx - x0
                var color = 0xff shl 24
                for (c in 0 until 3) {
                    val p = paper[c]
                    val above = p[y0 * sw + x0] * (1 - tx) + p[y0 * sw + x1] * tx
                    val below = p[y1 * sw + x0] * (1 - tx) + p[y1 * sw + x1] * tx
                    // not below 90: a large dark area (a photo, the table behind the page) stays dark
                    val bg = (above * (1 - ty) + below * ty).coerceAtLeast(90f)
                    val v = ((row[x] shr (16 - 8 * c)) and 0xff) * 255f / bg
                    val stretched = ((v - 60f) * 255f / (218f - 60f)).toInt().coerceIn(0, 255)
                    color = color or (stretched shl (16 - 8 * c))
                }
                row[x] = color
            }
            out.setPixels(row, 0, w, 0, y, w, 1)
        }
        val file = File(path.substringBeforeLast('.') + "-clean.jpg")
        FileOutputStream(file).use { out.compress(Bitmap.CompressFormat.JPEG, 90, it) }
        return file.path
    }

    private fun lightest(a: IntArray, w: Int, h: Int, r: Int): IntArray {
        val across = IntArray(w * h) { i ->
            val x = i % w
            var m = 0
            for (k in (x - r).coerceAtLeast(0)..(x + r).coerceAtMost(w - 1)) m = maxOf(m, a[i - x + k])
            m
        }
        return IntArray(w * h) { i ->
            val x = i % w
            val y = i / w
            var m = 0
            for (k in (y - r).coerceAtLeast(0)..(y + r).coerceAtMost(h - 1)) m = maxOf(m, across[k * w + x])
            m
        }
    }

    private fun blur(a: IntArray, w: Int, h: Int, r: Int): IntArray {
        val across = IntArray(w * h) { i ->
            val x = i % w
            var sum = 0
            for (k in -r..r) sum += a[i - x + (x + k).coerceIn(0, w - 1)]
            sum / (2 * r + 1)
        }
        return IntArray(w * h) { i ->
            val x = i % w
            val y = i / w
            var sum = 0
            for (k in -r..r) sum += across[(y + k).coerceIn(0, h - 1) * w + x]
            sum / (2 * r + 1)
        }
    }

    private fun recognize(path: String): Map<String, Any?> {
        val bitmap = load(path)
        val t = SystemClock.elapsedRealtime()
        val text = Tasks.await(recognizer.process(InputImage.fromBitmap(bitmap, 0)))
        val lines = text.textBlocks.flatMap { b ->
            b.lines.map { l ->
                mapOf("text" to l.text, "box" to box(l.boundingBox), "words" to l.elements.map { e -> mapOf("text" to e.text, "box" to box(e.boundingBox)) })
            }
        }
        return mapOf("width" to bitmap.width, "height" to bitmap.height, "ms" to (SystemClock.elapsedRealtime() - t), "lines" to lines)
    }
}
