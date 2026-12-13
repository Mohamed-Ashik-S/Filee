package app.filee.filee

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    private var aiCore: AiCoreBridge? = null
    private var speech: SpeechBridge? = null
    private var ocr: OcrBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        aiCore = AiCoreBridge(flutterEngine.dartExecutor.binaryMessenger)
        speech = SpeechBridge(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        ocr = OcrBridge(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onDestroy() {
        aiCore?.close()
        speech?.close()
        ocr?.close()
        super.onDestroy()
    }
}
