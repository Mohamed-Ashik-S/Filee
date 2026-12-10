package app.filee.filee

import android.os.SystemClock
import android.util.Log
import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.ExperimentalGenAiApi
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.common.FunctionArgValue
import com.google.mlkit.genai.common.GenAiException
import com.google.mlkit.genai.prompt.Feature
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import com.google.mlkit.genai.prompt.ModelPreference
import com.google.mlkit.genai.prompt.ModelReleaseStage
import com.google.mlkit.genai.prompt.SystemInstruction
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import com.google.mlkit.genai.prompt.generationConfig
import com.google.mlkit.genai.prompt.modelConfig
import com.google.mlkit.genai.schema.tools.FunctionDeclaration
import com.google.mlkit.genai.schema.tools.FunctionSchema
import com.google.mlkit.genai.schema.tools.FunctionType
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.launch

/**
 * Phase 0: Gemini Nano on the phone through AICore (ML Kit GenAI Prompt API), behind the Flutter channel
 * "filee/aicore". The model is Google's and lives in AICore; the app needs no internet permission for it.
 *
 * Methods (all take "stage": "stable" or "preview"; preview + fast is Gemini Nano 4 Fast):
 *  - status   -> {status, model, features, tokenLimit}
 *  - download -> {status} after the download finishes (progress goes to logcat, tag FileeAiCore)
 *  - generate {system, user, temperature, topK, maxTokens, tools?} -> {text, calls, ms, promptTokens, outputTokens}
 *    tools: [{name, description, params: {name: {type, description, enum?}}, required: [..]}]
 */
@OptIn(ExperimentalGenAiApi::class)
class AiCoreBridge(messenger: BinaryMessenger) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val models = mutableMapOf<String, GenerativeModel>()
    private val channel = MethodChannel(messenger, "filee/aicore")

    init {
        channel.setMethodCallHandler { call, result ->
            scope.launch {
                try {
                    result.success(handle(call))
                } catch (e: GenAiException) {
                    Log.w(TAG, "${call.method} failed", e)
                    result.error("genai_${e.errorCode}", e.message ?: "GenAI error ${e.errorCode}", null)
                } catch (e: Exception) {
                    Log.w(TAG, "${call.method} failed", e)
                    result.error("error", e.message ?: e.toString(), null)
                }
            }
        }
    }

    fun close() {
        channel.setMethodCallHandler(null)
        models.values.forEach { it.close() }
        models.clear()
        scope.cancel()
    }

    private fun model(stage: String): GenerativeModel = models.getOrPut(stage) {
        if (stage == "preview") {
            Generation.getClient(generationConfig {
                modelConfig = modelConfig {
                    releaseStage = ModelReleaseStage.PREVIEW
                    preference = ModelPreference.FAST
                }
            })
        } else {
            Generation.getClient()
        }
    }

    private suspend fun handle(call: MethodCall): Any? {
        val stage = call.argument<String>("stage") ?: "stable"
        val m = model(stage)
        return when (call.method) {
            "status" -> {
                val status = m.checkStatus()
                val out = mutableMapOf<String, Any?>("status" to statusName(status))
                if (status == FeatureStatus.AVAILABLE) {
                    out["model"] = m.getBaseModelName()
                    out["tokenLimit"] = m.getTokenLimit()
                    out["features"] = m.getAvailableFeatures().map { featureName(it) }
                }
                out
            }
            "download" -> {
                var failure: GenAiException? = null
                m.download().collect { s ->
                    when (s) {
                        is DownloadStatus.DownloadProgress -> Log.i(TAG, "download ${s.totalBytesDownloaded} bytes")
                        is DownloadStatus.DownloadFailed -> failure = s.e
                        else -> Log.i(TAG, "download $s")
                    }
                }
                failure?.let { throw it }
                mapOf("status" to statusName(m.checkStatus()))
            }
            "warmup" -> {
                val t = SystemClock.elapsedRealtime()
                m.warmup()
                mapOf("ms" to (SystemClock.elapsedRealtime() - t))
            }
            "generate" -> generate(m, call)
            else -> throw IllegalArgumentException("unknown method ${call.method}")
        }
    }

    private suspend fun generate(m: GenerativeModel, call: MethodCall): Map<String, Any?> {
        val system = call.argument<String>("system") ?: ""
        val user = call.argument<String>("user") ?: ""
        val tools = call.argument<List<Map<String, Any?>>>("tools")?.map(::declaration)
        val request = generateContentRequest(SystemInstruction(system), TextPart(user)) {
            temperature = (call.argument<Double>("temperature") ?: 0.0).toFloat()
            topK = call.argument<Int>("topK") ?: 1
            seed = 1
            maxOutputTokens = call.argument<Int>("maxTokens") ?: 200
            if (!tools.isNullOrEmpty()) setTools(tools)
        }
        val t = SystemClock.elapsedRealtime()
        val response = m.generateContent(request)
        val ms = SystemClock.elapsedRealtime() - t
        val c = response.candidates.firstOrNull()
        return mapOf(
            "text" to (c?.text ?: ""),
            "calls" to (c?.functionCalls ?: emptyList()).map { fc ->
                mapOf("name" to fc.name, "args" to fc.arguments.mapValues { (_, v) -> argText(v) })
            },
            "finishReason" to c?.finishReason,
            "ms" to ms,
            "promptTokens" to response.usageMetadata?.promptTokenCount,
            "outputTokens" to response.usageMetadata?.candidatesTokenCount,
        )
    }

    @Suppress("UNCHECKED_CAST")
    private fun declaration(t: Map<String, Any?>): FunctionDeclaration {
        val params = (t["params"] as? Map<String, Map<String, Any?>>).orEmpty()
        val name = t["name"] as String
        val description = t["description"] as? String ?: ""
        if (params.isEmpty()) return FunctionDeclaration(name, description)
        val properties = params.mapValues { (_, p) ->
            FunctionSchema(
                type = FunctionType.STRING,
                description = p["description"] as? String ?: "",
                enum = p["enum"] as? List<String>,
            )
        }
        val required = (t["required"] as? List<String>) ?: params.keys.toList()
        return FunctionDeclaration(
            name,
            description,
            FunctionSchema(type = FunctionType.OBJECT, description = "", properties = properties, required = required),
        )
    }

    private fun argText(v: FunctionArgValue): String = when (v) {
        is FunctionArgValue.StringValue -> v.value
        else -> v.toString()
    }

    private fun statusName(s: Int) = when (s) {
        FeatureStatus.AVAILABLE -> "available"
        FeatureStatus.DOWNLOADABLE -> "downloadable"
        FeatureStatus.DOWNLOADING -> "downloading"
        FeatureStatus.UNAVAILABLE -> "unavailable"
        else -> "unknown($s)"
    }

    private fun featureName(f: Int) = when (f) {
        Feature.SYSTEM_PROMPT -> "system_prompt"
        Feature.THINKING_MODE -> "thinking"
        Feature.PREFIX_CACHING -> "prefix_caching"
        Feature.STRUCTURED_OUTPUT -> "structured_output"
        Feature.FUNCTION_CALLING -> "function_calling"
        else -> "feature_$f"
    }

    companion object {
        private const val TAG = "FileeAiCore"
    }
}
