package dev.tokentitans.fillyyy

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.view.inputmethod.InputMethodManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
}
