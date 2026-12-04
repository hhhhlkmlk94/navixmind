package ai.navixmind

import ai.navixmind.services.LlamaNativeBridge
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.OpenableColumns
import android.system.ErrnoException
import android.system.OsConstants
import android.util.Log
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import com.chaquo.python.Python
import com.chaquo.python.android.AndroidPlatform
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.io.BufferedInputStream

class MainActivity : FlutterActivity() {
    private lateinit var pythonChannel: PythonMethodChannel
    private lateinit var llamaNativeBridge: LlamaNativeBridge
    private val FILE_CHANNEL = "ai.navixmind/file_opener"
    private val SHARE_CHANNEL = "ai.navixmind/share_receiver"
    private val GGUF_PICKER_CHANNEL = "ai.navixmind/gguf_picker"
    private val GGUF_PICKER_REQUEST = 40721

    private var shareChannel: MethodChannel? = null
    private var pendingShareData: Map<String, Any?>? = null
    private var flutterEngineReady = false
    private var pendingGgufPickerResult: MethodChannel.Result? = null

    // Shared file size limit — generous because files are processed locally
    // by Python, not sent directly to LLM cloud APIs.
    private val SHARE_SIZE_LIMIT = 500L * 1024 * 1024 // 500MB

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // Initialize Python with application context
        if (!Python.isStarted()) {
            Python.start(AndroidPlatform(applicationContext))
        }

        pythonChannel = PythonMethodChannel(flutterEngine)
        llamaNativeBridge = LlamaNativeBridge(flutterEngine, applicationContext)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            GGUF_PICKER_CHANNEL,
        ).setMethodCallHandler { call, result ->
            if (call.method != "pickAndImport") {
                result.notImplemented()
            } else if (pendingGgufPickerResult != null) {
                result.error("PICKER_BUSY", "A model picker is already open", null)
            } else {
                pendingGgufPickerResult = result
                val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                    addCategory(Intent.CATEGORY_OPENABLE)
                    type = "*/*"
                    putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                }
                try {
                    startActivityForResult(intent, GGUF_PICKER_REQUEST)
                } catch (error: Exception) {
                    pendingGgufPickerResult = null
                    result.error("PICKER_FAILED", error.message, null)
                }
            }
        }

        // File opener channel
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "openFile" -> {
                    val filePath = call.argument<String>("path")
                    if (filePath == null) {
                        result.error("INVALID_ARGUMENT", "File path is required", null)
                        return@setMethodCallHandler
                    }
                    openFile(filePath, result)
                }
                else -> result.notImplemented()
            }
        }

        // Share receiver channel
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
        flutterEngineReady = true

        // Deliver any buffered share data from cold start
        pendingShareData?.let { data ->
            shareChannel?.invokeMethod("onFilesShared", data)
            pendingShareData = null
        }

        // Handle share intent on cold start
        handleShareIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShareIntent(intent)
    }

    @Deprecated("Deprecated in Android API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != GGUF_PICKER_REQUEST) return
        val result = pendingGgufPickerResult ?: return
        pendingGgufPickerResult = null
        if (resultCode != RESULT_OK) {
            result.success(null)
            return
        }
        val uri = data?.data
        if (uri == null) {
            result.error("PICKER_FAILED", "No file was selected", null)
            return
        }
        CoroutineScope(Dispatchers.IO).launch {
            try {
                val imported = importGgufUri(uri)
                runOnUiThread { result.success(imported) }
            } catch (error: Exception) {
                val isNoSpace = error is ErrnoException && error.errno == OsConstants.ENOSPC ||
                    error.message.orEmpty().contains("no space left", ignoreCase = true) ||
                    error.message.orEmpty().contains("ENOSPC", ignoreCase = true)
                runOnUiThread {
                    result.error(
                        if (isNoSpace) "NO_SPACE" else "GGUF_IMPORT_FAILED",
                        error.message,
                        null,
                    )
                }
            }
        }
    }

    /** Stream directly from the SAF URI into the final model directory.
     * This avoids file_picker's temporary 5 GB cache copy plus a second 5 GB
     * app copy, which can exhaust otherwise available storage during import.
     */
    private fun importGgufUri(uri: Uri): Map<String, Any> {
        val resolver = contentResolver
        var name = "model.gguf"
        var reportedSize = -1L
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nameIndex >= 0) name = cursor.getString(nameIndex) ?: name
                    if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) reportedSize = cursor.getLong(sizeIndex)
                }
            }
        val safeName = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val modelDir = File(getExternalFilesDir(null) ?: filesDir, "gguf_models")
        if (!modelDir.exists() && !modelDir.mkdirs()) {
            throw java.io.IOException("Cannot create model directory: ${modelDir.absolutePath}")
        }
        val id = "gguf-${System.currentTimeMillis()}-${System.nanoTime() % 1_000_000}"
        val partial = File(modelDir, "$id-$safeName.partial")
        val finalFile = File(modelDir, "$id-$safeName")
        try {
            val input = resolver.openInputStream(uri)
                ?: throw java.io.IOException("Cannot open the selected document")
            var copied = 0L
            input.use { raw ->
                BufferedInputStream(raw).use { source ->
                    val header = ByteArray(4)
                    var headerRead = 0
                    while (headerRead < header.size) {
                        val count = source.read(header, headerRead, header.size - headerRead)
                        if (count < 0) break
                        headerRead += count
                    }
                    if (headerRead != 4 || String(header, Charsets.US_ASCII) != "GGUF") {
                        throw IllegalArgumentException("Selected file does not have a GGUF header")
                    }
                    partial.outputStream().buffered().use { output ->
                        output.write(header)
                        copied += header.size
                        val buffer = ByteArray(1024 * 1024)
                        while (true) {
                            val count = source.read(buffer)
                            if (count < 0) break
                            output.write(buffer, 0, count)
                            copied += count
                        }
                        output.flush()
                    }
                }
            }
            if (copied < 24 || (reportedSize >= 0 && copied != reportedSize)) {
                throw java.io.IOException("Selected GGUF document was incomplete ($copied/$reportedSize bytes)")
            }
            if (!partial.renameTo(finalFile)) {
                throw java.io.IOException("Could not finalize imported GGUF file")
            }
            return mapOf("path" to finalFile.absolutePath, "name" to name, "size" to copied)
        } catch (error: Exception) {
            partial.delete()
            throw error
        }
    }

    private fun handleShareIntent(intent: Intent) {
        val action = intent.action ?: return

        when (action) {
            Intent.ACTION_SEND -> {
                val uris = mutableListOf<Uri>()

                // Try EXTRA_STREAM first
                @Suppress("DEPRECATION")
                val streamUri = intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)
                if (streamUri != null) {
                    uris.add(streamUri)
                } else {
                    // Fallback: some apps use clipData instead
                    intent.clipData?.let { clipData ->
                        for (i in 0 until clipData.itemCount) {
                            clipData.getItemAt(i).uri?.let { uris.add(it) }
                        }
                    }
                }

                val extraText = intent.getStringExtra(Intent.EXTRA_TEXT)

                // Clear intent action to prevent re-processing on config changes
                intent.action = null

                if (uris.isNotEmpty() || extraText != null) {
                    processSharedUris(uris, extraText)
                }
            }
            Intent.ACTION_SEND_MULTIPLE -> {
                @Suppress("DEPRECATION")
                val uris = intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM) ?: arrayListOf()
                val extraText = intent.getStringExtra(Intent.EXTRA_TEXT)

                // Clear intent action to prevent re-processing on config changes
                intent.action = null

                if (uris.isNotEmpty() || extraText != null) {
                    processSharedUris(uris, extraText)
                }
            }
        }
    }

    private fun processSharedUris(uris: List<Uri>, extraText: String?) {
        CoroutineScope(Dispatchers.Main).launch {
            val files = withContext(Dispatchers.IO) {
                val sharedDir = File(filesDir, "navixmind_shared")
                sharedDir.mkdirs()

                // Clean up old shared files (older than 24 hours)
                cleanupOldSharedFiles(sharedDir)

                val usedNames = mutableSetOf<String>()
                val fileList = mutableListOf<Map<String, Any?>>()

                for (uri in uris) {
                    try {
                        // Resolve filename
                        var filename = resolveFilename(uri) ?: "shared_${System.currentTimeMillis()}.dat"

                        // Handle duplicate filenames
                        filename = deduplicateFilename(filename, usedNames)
                        usedNames.add(filename)

                        // Check file size before copying
                        val sizeLimit = SHARE_SIZE_LIMIT

                        // Open input stream and copy
                        val inputStream = contentResolver.openInputStream(uri)
                        if (inputStream == null) {
                            fileList.add(mapOf(
                                "path" to "",
                                "name" to filename,
                                "size" to 0L,
                                "error" to "Could not read file: $filename"
                            ))
                            continue
                        }

                        val destFile = File(sharedDir, filename)
                        inputStream.use { input ->
                            destFile.outputStream().use { output ->
                                input.copyTo(output)
                            }
                        }

                        val fileSize = destFile.length()

                        if (fileSize > sizeLimit) {
                            destFile.delete()
                            val limitMB = sizeLimit / (1024 * 1024)
                            fileList.add(mapOf(
                                "path" to "",
                                "name" to filename,
                                "size" to fileSize,
                                "error" to "$filename is too large (${formatSize(fileSize)}). Max: ${limitMB}MB"
                            ))
                            continue
                        }

                        fileList.add(mapOf(
                            "path" to destFile.absolutePath,
                            "name" to filename,
                            "size" to fileSize,
                            "error" to null
                        ))
                    } catch (e: Exception) {
                        Log.e("ShareReceiver", "Failed to process shared URI: $uri", e)
                        fileList.add(mapOf(
                            "path" to "",
                            "name" to (uri.lastPathSegment ?: "unknown") as String,
                            "size" to 0L,
                            "error" to "Failed to process file: ${e.message}"
                        ))
                    }
                }

                fileList
            }

            deliverSharedFiles(files, extraText)
        }
    }

    private fun deliverSharedFiles(files: List<Map<String, Any?>>, extraText: String?) {
        val data = mapOf(
            "files" to files,
            "text" to extraText
        )

        if (flutterEngineReady && shareChannel != null) {
            shareChannel?.invokeMethod("onFilesShared", data)
        } else {
            // Buffer for delivery after engine is ready
            pendingShareData = data
        }
    }

    private fun resolveFilename(uri: Uri): String? {
        try {
            contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (nameIndex >= 0) {
                        return cursor.getString(nameIndex)
                    }
                }
            }
        } catch (e: Exception) {
            Log.w("ShareReceiver", "Failed to resolve filename for $uri", e)
        }
        return uri.lastPathSegment
    }

    private fun deduplicateFilename(name: String, usedNames: Set<String>): String {
        if (name !in usedNames) return name

        val dotIndex = name.lastIndexOf('.')
        val baseName = if (dotIndex > 0) name.substring(0, dotIndex) else name
        val extension = if (dotIndex > 0) name.substring(dotIndex) else ""

        var counter = 1
        while ("${baseName}_$counter$extension" in usedNames) {
            counter++
        }
        return "${baseName}_$counter$extension"
    }

    private fun formatSize(bytes: Long): String {
        if (bytes < 1024) return "$bytes B"
        if (bytes < 1024 * 1024) return "${bytes / 1024} KB"
        return "${bytes / (1024 * 1024)} MB"
    }

    private fun cleanupOldSharedFiles(dir: File) {
        val cutoff = System.currentTimeMillis() - 24 * 60 * 60 * 1000
        dir.listFiles()?.forEach { file ->
            if (file.lastModified() < cutoff) {
                file.delete()
            }
        }
    }

    private fun openFile(filePath: String, result: MethodChannel.Result) {
        try {
            val file = File(filePath)
            if (!file.exists()) {
                result.error("FILE_NOT_FOUND", "File does not exist: $filePath", null)
                return
            }

            val uri = FileProvider.getUriForFile(
                this,
                "${applicationContext.packageName}.fileprovider",
                file
            )

            // Determine MIME type from extension
            val extension = MimeTypeMap.getFileExtensionFromUrl(file.name)
            val mimeType = MimeTypeMap.getSingleton().getMimeTypeFromExtension(extension) ?: "*/*"

            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, mimeType)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }

            // Don't use resolveActivity() — it returns null on Android 11+
            // due to package visibility filtering. Just try startActivity
            // and catch ActivityNotFoundException.
            try {
                startActivity(intent)
                result.success(true)
            } catch (e: android.content.ActivityNotFoundException) {
                result.success(false)
            }
        } catch (e: Exception) {
            result.error("OPEN_FAILED", e.message, null)
        }
    }

    override fun onDestroy() {
        pythonChannel.cleanup()
        llamaNativeBridge.cleanup()
        super.onDestroy()
    }
}
