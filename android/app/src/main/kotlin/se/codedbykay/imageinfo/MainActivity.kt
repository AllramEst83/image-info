package se.codedbykay.imageinfo

import android.content.Intent
import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: Map<String, Any?>? = null
    private var dartReady = false
    private var restored = false

    override fun onCreate(savedInstanceState: Bundle?) {
        // Read before super.onCreate, which calls configureFlutterEngine.
        restored = savedInstanceState != null
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "imageinfo/incoming")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            if (call.method == "getInitial") {
                dartReady = true
                val p = pending
                pending = null
                result.success(p)
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "imageinfo/files").setMethodCallHandler { call, result ->
            if (call.method == "saveImage") {
                saveImage(
                    call.argument<String>("path")!!,
                    call.argument<String>("name")!!,
                    call.argument<String>("mime")!!,
                    result,
                )
            } else {
                result.notImplemented()
            }
        }
        // Android hands over the old intent again when it recreates the activity or reopens the
        // app from the recent apps list. That file has already been opened.
        val fromHistory = (intent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!restored && !fromHistory) handleIntent(intent)
    }

    /// Copies a converted file into Pictures/Image Info (or Downloads/Image Info for
    /// types the gallery doesn't index, like PSD) using MediaStore. No permission needed on Android 10+.
    private fun saveImage(path: String, name: String, mime: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "Saving needs Android 10 or newer", null)
            return
        }
        thread {
            var uri: Uri? = null
            try {
                val gallery = mime != "image/vnd.adobe.photoshop"
                val collection = if (gallery) MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                else MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val folder = (if (gallery) Environment.DIRECTORY_PICTURES else Environment.DIRECTORY_DOWNLOADS) + "/Image Info"
                // Android only keeps the extension last ("a (1).psd") when the type is the one it
                // knows for that extension, and it has none for PSD.
                val type = if (gallery) mime else
                    MimeTypeMap.getSingleton().getMimeTypeFromExtension(name.substringAfterLast('.').lowercase())
                        ?: "application/octet-stream"
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(MediaStore.MediaColumns.MIME_TYPE, type)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val target = contentResolver.insert(collection, values)
                    ?: throw IllegalStateException("insert failed")
                uri = target
                contentResolver.openOutputStream(target)!!.use { out ->
                    File(path).inputStream().use { it.copyTo(out) }
                }
                val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                contentResolver.update(target, done, null, null)
                runOnUiThread { result.success(mapOf("uri" to target.toString(), "location" to folder)) }
            } catch (e: Exception) {
                Log.w("ImageInfo", "saveImage failed", e)
                // Don't leave a half-written, hidden file behind.
                try { uri?.let { contentResolver.delete(it, null, null) } } catch (_: Exception) {}
                runOnUiThread { result.error("failed", e.message, null) }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    /// Sends a message to Dart, or keeps the latest one until Dart asks for it.
    private fun send(message: Map<String, Any?>) = runOnUiThread {
        if (dartReady) channel?.invokeMethod("incoming", message) else pending = message
    }

    private fun handleIntent(intent: Intent?) {
        val uri: Uri = try {
            when (intent?.action) {
                Intent.ACTION_VIEW -> intent.data
                Intent.ACTION_SEND -> @Suppress("DEPRECATION") (intent.getParcelableExtra<android.os.Parcelable>(Intent.EXTRA_STREAM) as? Uri)
                else -> null
            }
        } catch (e: Exception) {
            Log.w("ImageInfo", "Malformed intent", e)
            null
        } ?: return
        val mime = intent?.type
        send(mapOf("state" to "loading"))
        thread {
            var out: File? = null
            try {
                var name = "image"
                try {
                    contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                        if (c.moveToFirst()) name = c.getString(0) ?: name
                    }
                } catch (e: Exception) {
                    // The name is only for show.
                    Log.w("ImageInfo", "No display name", e)
                }
                val dir = File(cacheDir, "incoming").apply { mkdirs() }
                // Names come from other apps, so they must not be able to point outside this folder.
                val safe = name.replace(Regex("[^A-Za-z0-9._-]"), "_").takeLast(80)
                val file = File(dir, "${System.currentTimeMillis()}_$safe")
                out = file
                val input = contentResolver.openInputStream(uri) ?: throw IllegalStateException("no data")
                input.use { i -> file.outputStream().use { i.copyTo(it) } }
                send(
                    mapOf(
                        "path" to file.absolutePath,
                        "name" to name.replace(Regex("[\\p{Cntrl}/\\\\]"), "_"),
                        "size" to file.length(),
                        "mime" to mime,
                    )
                )
            } catch (e: Exception) {
                Log.w("ImageInfo", "Could not read incoming file", e)
                out?.delete()
                send(mapOf("state" to "error"))
            }
        }
    }
}
