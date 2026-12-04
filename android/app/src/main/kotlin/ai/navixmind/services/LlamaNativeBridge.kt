package ai.navixmind.services

import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/** Local llama-server lifecycle with NPU -> OpenCL GPU -> CPU retry. */
class LlamaNativeBridge(
    engine: FlutterEngine,
    private val context: Context,
) {
    companion object {
        private const val TAG = "NavixLlama"
        private const val CHANNEL = "ai.navixmind/llama"
        private const val STREAM_CHANNEL = "ai.navixmind/llama_stream"
        private const val PORT = 18765
        private const val READY_URL = "http://localhost:$PORT/health"
        private const val CHAT_URL = "http://localhost:$PORT/v1/chat/completions"
    }

    private external fun nativeStart(
        path: String,
        device: String,
        nativeDir: String,
        dspDir: String,
        port: Int,
        contextSize: Int,
    ): Boolean
    private external fun nativeStop()
    private external fun nativeIsRunning(): Boolean
    private external fun nativeExitCode(): Int
    private external fun nativeBackend(): String
    private external fun nativeDevices(nativeDir: String, dspDir: String): String

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val http = OkHttpClient.Builder()
        .connectTimeout(3, TimeUnit.SECONDS)
        .readTimeout(300, TimeUnit.SECONDS)
        .build()
    private val channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
    @Volatile private var streamSink: EventChannel.EventSink? = null
    private var activePath: String? = null
    private var actualBackend: String? = null
    private val lifecycle = Mutex()
    private val mediaType = "application/json; charset=utf-8".toMediaType()

    init {
        System.loadLibrary("llama_srv_jni")
        EventChannel(engine.dartExecutor.binaryMessenger, STREAM_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    streamSink = events
                }

                override fun onCancel(arguments: Any?) {
                    streamSink = null
                }
            })
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "loadModel" -> {
                    val path = call.argument<String>("modelPath")
                    if (path.isNullOrBlank()) result.error("INVALID_ARGS", "modelPath is required", null)
                    else {
                        scope.launch {
                            val info = runCatching { lifecycle.withLock { loadWithFallback(path) } }
                            Handler(Looper.getMainLooper()).post {
                                info.fold(
                                    onSuccess = result::success,
                                    onFailure = { result.error("LOAD_FAILED", it.message, null) },
                                )
                            }
                        }
                    }
                }
                "generate" -> scope.launch {
                    val response = runCatching {
                        lifecycle.withLock {
                            val messages = call.argument<String>("messagesJson") ?: "[]"
                            val tools = call.argument<String>("toolsJson")
                            val tokens = call.argument<Int>("maxTokens") ?: 2048
                            val streamId = call.argument<String>("streamId")
                            generate(messages, tools, tokens, streamId)
                        }
                    }
                    Handler(Looper.getMainLooper()).post {
                        response.fold(
                            onSuccess = result::success,
                            onFailure = { result.error("INFERENCE_FAILED", it.message, null) },
                        )
                    }
                }
                "unloadModel" -> {
                    scope.launch {
                        lifecycle.withLock {
                            activePath = null
                            stopServer()
                        }
                        Handler(Looper.getMainLooper()).post { result.success(null) }
                    }
                }
                "getBackend" -> result.success(actualBackend)
                else -> result.notImplemented()
            }
        }
    }

    private suspend fun loadWithFallback(path: String): Map<String, Any> {
        require(path.endsWith(".gguf", ignoreCase = true)) { "Select a .gguf model" }
        require(java.io.File(path).isFile) { "GGUF file not found: $path" }
        val nativeDir = context.applicationInfo.nativeLibraryDir
        val dspDir = context.filesDir.absolutePath + "/hexagon"
        unpackHexagonAssets(dspDir)
        val devices = probeDevices(nativeDir, dspDir)
        val ordered = listOfNotNull(
            devices.firstOrNull { it.second == "hexagon" },
            devices.firstOrNull { it.second == "opencl" },
            devices.firstOrNull { it.second == "vulkan" },
            "CPU" to "CPU",
        ).distinct()
        var lastError: String? = null
        for ((device, backend) in ordered) {
            Log.i(TAG, "Loading ${java.io.File(path).name} with backend=$backend device=$device")
            try {
                nativeStop()
                actualBackend = null
                val started = nativeStart(
                    path,
                    if (backend == "CPU") "" else device,
                    nativeDir,
                    dspDir,
                    PORT,
                    4096,
                )
                check(started) { "Native server is already running" }
                if (waitForReady()) {
                    activePath = path
                    actualBackend = backend
                    return mapOf("backend" to backend, "device" to device, "modelPath" to path)
                }
                lastError = "backend=$backend exit=${nativeExitCode()}"
            } catch (e: Exception) {
                lastError = "backend=$backend: ${e.message}"
            }
            nativeStop()
            actualBackend = null
        }
        activePath = null
        throw IllegalStateException("GGUF did not load with NPU, GPU, or CPU ($lastError)")
    }

    private suspend fun probeDevices(nativeDir: String, dspDir: String): List<Pair<String, String>> {
        val array = runCatching {
            org.json.JSONArray(nativeDevices(nativeDir, dspDir))
        }.getOrNull() ?: return emptyList()
        return (0 until array.length()).mapNotNull { index ->
            val device = array.optJSONObject(index) ?: return@mapNotNull null
            device.optString("name") to device.optString("backend", "cpu")
        }
    }

    private fun unpackHexagonAssets(destination: String) {
        val target = java.io.File(destination)
        val marker = java.io.File(target, ".runtime-ready")
        val names = context.assets.list("hexagon").orEmpty().filter { it.endsWith(".so") }.sorted()
        val signature = names.joinToString("\n")
        if (marker.exists() && runCatching { marker.readText() == signature }.getOrDefault(false) &&
            names.all { java.io.File(target, it).isFile }
        ) return
        target.mkdirs()
        target.listFiles()?.filter { it.name.endsWith(".so") && it.name !in names }?.forEach { it.delete() }
        for (name in names) {
            context.assets.open("hexagon/$name").use { input ->
                java.io.File(target, name).outputStream().use { output -> input.copyTo(output) }
            }
        }
        marker.writeText(signature)
    }

    private suspend fun waitForReady(): Boolean {
        repeat(180) {
            if (!nativeIsRunning()) return false
            val ready = runCatching {
                http.newCall(Request.Builder().url(READY_URL).get().build()).execute().use {
                    it.isSuccessful
                }
            }.getOrDefault(false)
            if (ready) return true
            delay(1000)
        }
        return false
    }

    private suspend fun generate(
        messagesJson: String,
        toolsJson: String?,
        maxTokens: Int,
        streamId: String?,
    ): String =
        withContext(Dispatchers.IO) {
            check(activePath != null && nativeIsRunning()) { "No GGUF model is loaded" }
            val messages = convertMessages(org.json.JSONArray(messagesJson))
            val body = JSONObject().apply {
                put("model", activePath)
                put("messages", messages)
                put("max_tokens", maxTokens)
                put("stream", streamId != null)
                if (!toolsJson.isNullOrBlank()) {
                    put("tools", toOpenAiTools(org.json.JSONArray(toolsJson)))
                }
            }
            val request = Request.Builder().url(CHAT_URL)
                .post(body.toString().toRequestBody(mediaType)).build()
            http.newCall(request).execute().use { response ->
                if (streamId != null) {
                    return@withContext readStreamingResponse(response, streamId)
                }
                val text = response.body?.string().orEmpty()
                if (!response.isSuccessful) error("llama.cpp returned HTTP ${response.code}: $text")
                val completion = JSONObject(text)
                val choice = completion.optJSONArray("choices")?.optJSONObject(0)
                    ?: error("llama.cpp response has no choices")
                val message = choice.optJSONObject("message") ?: JSONObject()
                val blocks = org.json.JSONArray()
                val content = message.optString("content")
                if (content.isNotEmpty()) blocks.put(JSONObject().put("type", "text").put("text", content))
                message.optJSONArray("tool_calls")?.let { calls ->
                    for (i in 0 until calls.length()) {
                        val call = calls.optJSONObject(i) ?: continue
                        val fn = call.optJSONObject("function") ?: continue
                        val args = runCatching { JSONObject(fn.optString("arguments", "{}")) }
                            .getOrDefault(JSONObject())
                        blocks.put(JSONObject().put("type", "tool_use")
                            .put("id", call.optString("id", "local-call-$i"))
                            .put("name", fn.optString("name"))
                            .put("input", args))
                    }
                }
                val usage = completion.optJSONObject("usage") ?: JSONObject()
                JSONObject().put("content", blocks)
                    .put("stop_reason", if (blocks.toString().contains("tool_use")) "tool_use" else "end_turn")
                    .put("usage", JSONObject()
                        .put("input_tokens", usage.optInt("prompt_tokens"))
                        .put("output_tokens", usage.optInt("completion_tokens")))
                    .toString()
            }
        }

    private fun emitTextDelta(streamId: String, text: String) {
        if (text.isEmpty()) return
        Handler(Looper.getMainLooper()).post {
            streamSink?.success(mapOf("stream_id" to streamId, "text" to text, "action" to "append"))
        }
    }

    private fun readStreamingResponse(response: okhttp3.Response, streamId: String): String {
        if (!response.isSuccessful) {
            error("llama.cpp returned HTTP ${response.code}: ${response.body?.string().orEmpty()}")
        }
        val calls = sortedMapOf<Int, JSONObject>()
        val text = StringBuilder()
        var promptTokens = 0
        var completionTokens = 0
        val source = response.body?.source() ?: error("llama.cpp returned an empty stream")
        while (!source.exhausted()) {
            val line = source.readUtf8Line() ?: break
            if (!line.startsWith("data:")) continue
            val data = line.removePrefix("data:").trim()
            if (data.isEmpty() || data == "[DONE]") continue
            val chunk = runCatching { JSONObject(data) }.getOrNull() ?: continue
            chunk.optJSONObject("usage")?.let { usage ->
                promptTokens = usage.optInt("prompt_tokens", promptTokens)
                completionTokens = usage.optInt("completion_tokens", completionTokens)
            }
            val choice = chunk.optJSONArray("choices")?.optJSONObject(0) ?: continue
            val delta = choice.optJSONObject("delta") ?: continue
            delta.optString("content").takeIf { it.isNotEmpty() }?.let { piece ->
                text.append(piece)
                emitTextDelta(streamId, piece)
            }
            delta.optJSONArray("tool_calls")?.let { deltas ->
                for (i in 0 until deltas.length()) {
                    val part = deltas.optJSONObject(i) ?: continue
                    val index = part.optInt("index", i)
                    val call = calls.getOrPut(index) { JSONObject()
                        .put("id", "").put("name", "").put("arguments", "") }
                    if (part.has("id")) call.put("id", part.optString("id"))
                    val fn = part.optJSONObject("function") ?: continue
                    if (fn.has("name")) call.put("name", call.optString("name") + fn.optString("name"))
                    if (fn.has("arguments")) call.put("arguments", call.optString("arguments") + fn.optString("arguments"))
                }
            }
        }
        val blocks = org.json.JSONArray()
        if (text.isNotEmpty()) blocks.put(JSONObject().put("type", "text").put("text", text.toString()))
        calls.forEach { (index, call) ->
            val input = runCatching { JSONObject(call.optString("arguments", "{}")) }
                .getOrDefault(JSONObject())
            blocks.put(JSONObject().put("type", "tool_use")
                .put("id", call.optString("id").ifEmpty { "local-call-$index" })
                .put("name", call.optString("name")).put("input", input))
        }
        return JSONObject().put("content", blocks)
            .put("stop_reason", if (calls.isNotEmpty()) "tool_use" else "end_turn")
            .put("usage", JSONObject().put("input_tokens", promptTokens).put("output_tokens", completionTokens))
            .toString()
    }

    private suspend fun stopServer() = withContext(Dispatchers.IO) {
        runCatching { nativeStop() }.onFailure { Log.w(TAG, "Native shutdown: ${it.message}") }
        actualBackend = null
    }

    private fun convertMessages(messages: org.json.JSONArray): org.json.JSONArray {
        val result = org.json.JSONArray()
        for (i in 0 until messages.length()) {
            val item = messages.optJSONObject(i) ?: continue
            val role = item.optString("role", "user")
            val content = item.opt("content")
            if (content !is org.json.JSONArray) {
                result.put(item)
                continue
            }
            if (role == "assistant") {
                val text = mutableListOf<String>()
                val calls = org.json.JSONArray()
                for (j in 0 until content.length()) {
                    val block = content.optJSONObject(j) ?: continue
                    when (block.optString("type")) {
                        "text" -> text += block.optString("text")
                        "tool_use" -> calls.put(JSONObject()
                            .put("id", block.optString("id"))
                            .put("type", "function")
                            .put("function", JSONObject()
                                .put("name", block.optString("name"))
                                .put("arguments", block.optJSONObject("input")?.toString() ?: "{}")))
                    }
                }
                if (text.isNotEmpty() || calls.length() > 0) {
                    result.put(JSONObject().put("role", "assistant")
                        .put("content", text.joinToString("\n").takeIf { it.isNotEmpty() })
                        .apply { if (calls.length() > 0) put("tool_calls", calls) })
                }
            } else {
                val userText = mutableListOf<String>()
                val toolResults = mutableListOf<JSONObject>()
                for (j in 0 until content.length()) {
                    val block = content.optJSONObject(j) ?: continue
                    when (block.optString("type")) {
                        "text" -> userText += block.optString("text")
                        "tool_result" -> {
                            val blockContent = block.opt("content")
                            val resultText = when (blockContent) {
                                is org.json.JSONArray -> (0 until blockContent.length())
                                    .mapNotNull { blockContent.optJSONObject(it)?.optString("text") }
                                    .joinToString("\n")
                                else -> blockContent?.toString().orEmpty()
                            }
                            toolResults += JSONObject().put("role", "tool")
                                .put("tool_call_id", block.optString("tool_use_id"))
                                .put("content", if (block.optBoolean("is_error")) "Tool error: $resultText" else resultText)
                        }
                    }
                }
                if (userText.isNotEmpty()) result.put(JSONObject()
                    .put("role", "user").put("content", userText.joinToString("\n")))
                toolResults.forEach(result::put)
            }
        }
        return result
    }

    private fun toOpenAiTools(input: org.json.JSONArray): org.json.JSONArray {
        val output = org.json.JSONArray()
        for (i in 0 until input.length()) {
            val tool = input.optJSONObject(i) ?: continue
            val name = tool.optString("name")
            if (tool.optString("type") == "function" && tool.has("function")) {
                output.put(tool)
            } else {
                val parameters = tool.optJSONObject("input_schema") ?: JSONObject()
                output.put(JSONObject().put("type", "function").put("function", JSONObject()
                    .put("name", name)
                    .put("description", tool.optString("description"))
                    .put("parameters", parameters)))
            }
        }
        return output
    }

    fun cleanup() {
        channel.setMethodCallHandler(null)
        activePath = null
        scope.cancel()
        runCatching { nativeStop() }.onFailure { Log.w(TAG, "Native shutdown: ${it.message}") }
    }
}
