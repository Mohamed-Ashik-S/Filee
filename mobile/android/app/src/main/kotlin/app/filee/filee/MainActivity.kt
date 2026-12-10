package app.filee.filee

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var aiCore: AiCoreBridge? = null
    private var speech: SpeechBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        aiCore = AiCoreBridge(flutterEngine.dartExecutor.binaryMessenger)
        speech = SpeechBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onDestroy() {
        aiCore?.close()
        speech?.close()
        super.onDestroy()
    }
}
