package se.codedbykay.imageinfo

import android.content.Intent
import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pending: Map<String, Any?>? = null
    private var dartReady = false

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
        handleIntent(intent)
    }

    /// Copies a converted file into Pictures/Image Info (or Downloads/Image Info for
    /// types the gallery doesn't index, like PSD) using MediaStore. No permission needed on Android 10+.
    private fun saveImage(path: String, name: String, mime: String, result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "Saving needs Android 10 or newer", null)
            return
        }
        thread {
            try {
                val gallery = mime != "image/vnd.adobe.photoshop"
                val collection = if (gallery) MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                else MediaStore.Downloads.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
                val folder = (if (gallery) Environment.DIRECTORY_PICTURES else Environment.DIRECTORY_DOWNLOADS) + "/Image Info"
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                    put(MediaStore.MediaColumns.MIME_TYPE, mime)
                    put(MediaStore.MediaColumns.RELATIVE_PATH, folder)
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
                val uri = contentResolver.insert(collection, values)
                    ?: throw IllegalStateException("insert failed")
                contentResolver.openOutputStream(uri)!!.use { out ->
                    File(path).inputStream().use { it.copyTo(out) }
                }
                val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
                contentResolver.update(uri, done, null, null)
                runOnUiThread { result.success(mapOf("uri" to uri.toString(), "location" to folder)) }
            } catch (e: Exception) {
                Log.w("ImageInfo", "saveImage failed", e)
                runOnUiThread { result.error("failed", e.message, null) }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        val uri: Uri? = when (intent.action) {
            Intent.ACTION_VIEW -> intent.data
            Intent.ACTION_SEND -> @Suppress("DEPRECATION") intent.getParcelableExtra(Intent.EXTRA_STREAM)
            else -> null
        }
        if (uri == null) return
        val mime = intent.type
        thread {
            try {
                var name = "image"
                var size = -1L
                contentResolver.query(uri, null, null, null, null)?.use { c ->
                    if (c.moveToFirst()) {
                        val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        val s = c.getColumnIndex(OpenableColumns.SIZE)
                        if (n >= 0) name = c.getString(n) ?: name
                        if (s >= 0 && !c.isNull(s)) size = c.getLong(s)
                    }
                }
                val dir = File(cacheDir, "incoming").apply { mkdirs() }
                val safe = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
                val out = File(dir, "${System.currentTimeMillis()}_$safe")
                contentResolver.openInputStream(uri)?.use { input ->
                    out.outputStream().use { input.copyTo(it) }
                } ?: return@thread
                val payload = mapOf(
                    "path" to out.absolutePath,
                    "name" to name,
                    "size" to out.length(),
                    "mime" to mime,
                )
                runOnUiThread {
                    if (dartReady) channel?.invokeMethod("incoming", payload) else pending = payload
                }
            } catch (e: Exception) {
                // Unreadable URI: ignore; the user can open the file from inside the app.
                Log.w("ImageInfo", "Could not read incoming file", e)
            }
        }
    }
}
