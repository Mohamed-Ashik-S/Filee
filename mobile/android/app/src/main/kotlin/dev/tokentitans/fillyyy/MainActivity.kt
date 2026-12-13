package dev.tokentitans.fillyyy

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.app.Activity
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import java.io.ByteArrayOutputStream
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    private var pendingPick: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Forms fetched from the internet or picked from Downloads (online_forms.dart)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "filly/files").setMethodCallHandler { call, result ->
            when (call.method) {
                "renderPdf" -> {
                    val pdf = call.argument<ByteArray>("pdf")
                    val pages = call.argument<List<Int>>("pages") ?: listOf(1)
                    if (pdf == null) { result.success(null); return@setMethodCallHandler }
                    val main = Handler(Looper.getMainLooper())
                    Thread {
                        val out = try { renderPdf(pdf, pages) } catch (e: Exception) { null }
                        main.post { result.success(out) }
                    }.start()
                }
                "pickDocument" -> {
                    pendingPick?.success(null)
                    pendingPick = result
                    val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                        .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/pdf", "image/*"))
                    try { startActivityForResult(intent, PICK_DOCUMENT) } catch (e: Exception) { pendingPick = null; result.success(null) }
                }
                else -> result.notImplemented()
            }
        }
        // Lets the app check and switch on the Filly keyboard (FillyyyKeyboard.kt)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fillyyy/keyboard").setMethodCallHandler { call, result ->
            val imm = getSystemService(INPUT_METHOD_SERVICE) as InputMethodManager
            val id = ComponentName(this, FillyyyKeyboard::class.java).flattenToShortString()
            when (call.method) {
                "status" -> {
                    val enabled = imm.enabledInputMethodList.any { it.id == id || it.id == ComponentName(this, FillyyyKeyboard::class.java).flattenToString() }
                    val current = Settings.Secure.getString(contentResolver, Settings.Secure.DEFAULT_INPUT_METHOD) ?: ""
                    result.success(mapOf("enabled" to enabled, "current" to current.contains("FillyyyKeyboard")))
                }
                "openSettings" -> { startActivity(Intent(Settings.ACTION_INPUT_METHOD_SETTINGS).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)); result.success(null) }
                "pick" -> { imm.showInputMethodPicker(); result.success(null) }
                "openUrl" -> {
                    val url = call.arguments as? String ?: ""
                    // only secure web pages
                    if (url.startsWith("https://")) startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(null)
                }
                // Online / Offline switch: open the on-device app if it is installed
                "openOffline" -> {
                    val offline = packageManager.getLaunchIntentForPackage("app.filee.offline")
                    if (offline != null) startActivity(offline)
                    result.success(offline != null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_DOCUMENT) return
        val result = pendingPick ?: return
        pendingPick = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) { result.success(null); return }
        val main = Handler(Looper.getMainLooper())
        Thread {
            val out = try {
                val mime = contentResolver.getType(uri) ?: ""
                val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                when {
                    bytes == null || bytes.size > MAX_FILE -> null
                    mime == "application/pdf" || bytes.startsWith("%PDF") -> mapOf("kind" to "pdf", "bytes" to bytes)
                    else -> BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.let { mapOf("kind" to "image", "bytes" to jpeg(scaleDown(it, 2400))) }
                }
            } catch (e: Exception) { null }
            main.post { result.success(out) }
        }.start()
    }

    /** Draws the chosen pages (counted from 1) one under another on white, as one JPEG */
    private fun renderPdf(pdf: ByteArray, pages: List<Int>): Map<String, Any>? {
        val file = File.createTempFile("form", ".pdf", cacheDir)
        try {
            file.writeBytes(pdf)
            ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
                PdfRenderer(fd).use { renderer ->
                    val wanted = pages.filter { it in 1..renderer.pageCount }.ifEmpty { listOf(1) }
                    val width = 1400
                    val bitmaps = wanted.map { n ->
                        renderer.openPage(n - 1).use { page ->
                            val height = (width.toFloat() * page.height / page.width).toInt()
                            Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also {
                                it.eraseColor(Color.WHITE)
                                page.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            }
                        }
                    }
                    val all = Bitmap.createBitmap(width, bitmaps.sumOf { it.height }, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(all)
                    canvas.drawColor(Color.WHITE)
                    var y = 0f
                    for (b in bitmaps) { canvas.drawBitmap(b, 0f, y, null); y += b.height; b.recycle() }
                    val digest = MessageDigest.getInstance("SHA-256").digest(pdf).joinToString("") { "%02x".format(it) }
                    return mapOf("image" to jpeg(all), "sha256" to digest, "pageCount" to renderer.pageCount)
                }
            }
        } finally {
            file.delete()
        }
    }

    private fun scaleDown(b: Bitmap, max: Int): Bitmap {
        val big = maxOf(b.width, b.height)
        if (big <= max) return b
        val k = max.toFloat() / big
        return Bitmap.createScaledBitmap(b, (b.width * k).toInt(), (b.height * k).toInt(), true)
    }

    private fun jpeg(b: Bitmap): ByteArray = ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, 90, it) }.toByteArray()

    private fun ByteArray.startsWith(prefix: String) = size >= prefix.length && prefix.indices.all { this[it] == prefix[it].code.toByte() }

    companion object {
        private const val PICK_DOCUMENT = 4071
        private const val MAX_FILE = 30 * 1024 * 1024
    }
}
