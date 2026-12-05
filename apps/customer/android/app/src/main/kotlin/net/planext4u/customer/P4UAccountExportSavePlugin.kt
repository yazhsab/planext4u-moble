package net.planext4u.customer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.DocumentsContract
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.OutputStream
import java.security.MessageDigest
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/** Explicit SAF save only. No public storage permission, persistent URI grant,
 * URL opening, provider credential, or automatic file transfer. */
class P4UAccountExportSavePlugin : FlutterPlugin, ActivityAware,
    MethodChannel.MethodCallHandler, PluginRegistry.ActivityResultListener {
    private lateinit var channel: MethodChannel
    private lateinit var context: Context
    private var activity: Activity? = null
    private var binding: ActivityPluginBinding? = null
    private val worker = Executors.newSingleThreadExecutor()
    private var pending: Pending? = null
    private val requests = mutableMapOf<Int, Pending>()
    private var nextCode = 48700

    private class Pending(val id: String, var bytes: ByteArray, val name: String,
                          val expiry: Long, val result: MethodChannel.Result, val code: Int) {
        val completed = AtomicBoolean(false)
        @Volatile var cancelled = false
        @Volatile var committed = false
        @Volatile var pickerLaunched = false
        @Volatile var uri: Uri? = null
        @Volatile var stream: OutputStream? = null
    }
    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "net.planext4u/account_export_save")
        channel.setMethodCallHandler(this)
    }
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        cancelCurrent(null)
        channel.setMethodCallHandler(null)
        worker.shutdown()
    }
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        this.binding = binding
        activity = binding.activity
        binding.addActivityResultListener(this)
    }
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) = onAttachedToActivity(binding)
    override fun onDetachedFromActivityForConfigChanges() = detachActivity()
    override fun onDetachedFromActivity() = detachActivity()
    private fun detachActivity() {
        cancelCurrent(null)
        binding?.removeActivityResultListener(this)
        binding = null
        activity = null
    }
    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "cancel") {
            val id = (call.arguments as? Map<*, *>)?.get("request_id") as? String
            if (id != null && pending?.id == id) cancelCurrent(result) else result.success(null)
            return
        }
        if (call.method != "save") { result.notImplemented(); return }
        val args = call.arguments as? Map<*, *>
        val id = args?.get("request_id") as? String
        val bytes = args?.get("bytes") as? ByteArray
        val name = args?.get("file_name") as? String
        val expected = args?.get("sha256") as? String
        val length = (args?.get("byte_length") as? Number)?.toLong()
        val expiry = (args?.get("expires_at_ms") as? Number)?.toLong()
        val host = activity
        if (pending != null || host == null || host.isFinishing || requests.size >= 64) {
            result.error("EXPORT_SAVE_BUSY", "A file save is unavailable right now.", null); return
        }
        if (id == null || !Regex("^[a-f0-9-]{36}$").matches(id) || bytes == null || bytes.isEmpty() ||
            bytes.size > (32 shl 20) || length != bytes.size.toLong() || name == null ||
            !Regex("^[A-Za-z0-9][A-Za-z0-9._ -]{0,123}\\.zip$").matches(name) || name.contains("..") ||
            expected == null || !Regex("^[a-f0-9]{64}$").matches(expected) || expiry == null || expiry <= System.currentTimeMillis()) {
            result.error("EXPORT_SAVE_INVALID", "The export could not be verified.", null); return
        }
        while (requests.containsKey(nextCode)) { nextCode++; if (nextCode >= 49700) nextCode = 48700 }
        val code = nextCode
        nextCode = if (nextCode + 1 >= 49700) 48700 else nextCode + 1
        val p = Pending(id, bytes, name, expiry, result, code)
        pending = p
        requests[p.code] = p
        execute {
            val digest = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { (it.toInt() and 255).toString(16).padStart(2, '0') }
            host.runOnUiThread {
                if (pending !== p || p.cancelled || p.expiry <= System.currentTimeMillis() || digest != expected) {
                    finish(p, false, "EXPORT_SAVE_INVALID"); return@runOnUiThread
                }
                try {
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/zip"
                        putExtra(Intent.EXTRA_TITLE, p.name)
                        addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    }
                    p.pickerLaunched = true
                    host.startActivityForResult(intent, p.code)
                } catch (_: Exception) { requests.remove(p.code); finish(p, false, "EXPORT_SAVE_UNAVAILABLE") }
            }
        }
    }
    override fun onActivityResult(code: Int, resultCode: Int, data: Intent?): Boolean {
        val p = requests.remove(code) ?: return false
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || uri.scheme != "content") {
            finish(p, false, null); return true
        }
        p.uri = uri // Only the new document returned by our CREATE_DOCUMENT request.
        if (p.cancelled || pending !== p) { cleanupAndFinish(p, false, null); return true }
        channel.invokeMethod("authorize", mapOf("request_id" to p.id), object : MethodChannel.Result {
            override fun success(value: Any?) {
                if (value != true || p.cancelled || pending !== p || p.expiry <= System.currentTimeMillis()) {
                    cleanupAndFinish(p, false, null); return
                }
                execute { write(p, uri) }
            }
            override fun error(code: String, message: String?, details: Any?) = cleanupAndFinish(p, false, null)
            override fun notImplemented() = cleanupAndFinish(p, false, null)
        })
        return true
    }
    private fun write(p: Pending, uri: Uri) {
        try {
            if (p.cancelled || p.expiry <= System.currentTimeMillis()) throw IllegalStateException()
            val output = context.contentResolver.openOutputStream(uri, "w") ?: throw IllegalStateException()
            p.stream = output
            output.use {
                var offset = 0
                while (offset < p.bytes.size) {
                    if (p.cancelled || p.expiry <= System.currentTimeMillis()) throw IllegalStateException()
                    val count = minOf(65536, p.bytes.size - offset)
                    it.write(p.bytes, offset, count)
                    offset += count
                }
                it.flush()
            }
            p.stream = null
            synchronized(p) {
                if (p.cancelled || p.expiry <= System.currentTimeMillis()) throw IllegalStateException()
                p.committed = true
            }
            finish(p, true, null)
        } catch (_: Exception) {
            val clean = cleanup(p)
            finish(p, false, if (p.cancelled && clean) null else if (!clean) "EXPORT_SAVE_CLEANUP_FAILED" else "EXPORT_SAVE_FAILED")
        }
    }
    private fun cleanup(p: Pending): Boolean {
        synchronized(p) {
            if (p.committed) return true
            try { p.stream?.close() } catch (_: Exception) { }
            p.stream = null
            val uri = p.uri ?: return true
            return try {
                val deleted = DocumentsContract.deleteDocument(context.contentResolver, uri)
                if (deleted) p.uri = null
                deleted
            } catch (_: Exception) { false }
        }
    }
    private fun cleanupAndFinish(p: Pending, saved: Boolean, error: String?) {
        execute { val clean = cleanup(p); finish(p, saved, if (clean) error else "EXPORT_SAVE_CLEANUP_FAILED") }
    }
    private fun cancelCurrent(reply: MethodChannel.Result?) {
        val p = pending
        if (p == null) { reply?.success(null); return }
        synchronized(p) { if (!p.committed) p.cancelled = true }
        try { p.stream?.close() } catch (_: Exception) { }
        try { activity?.finishActivity(p.code) } catch (_: Exception) { }
        execute {
            val clean = cleanup(p)
            finish(p, p.committed, if (clean) null else "EXPORT_SAVE_CLEANUP_FAILED")
            android.os.Handler(android.os.Looper.getMainLooper()).post {
                if (clean) reply?.success(null) else reply?.error("EXPORT_SAVE_CLEANUP_FAILED", "The new partial file could not be removed.", null)
            }
        }
    }
    private fun execute(action: () -> Unit) {
        try { worker.execute(action) } catch (_: java.util.concurrent.RejectedExecutionException) {
            // Late result cleanup after engine detachment must remain safe.
            Thread(action, "p4u-export-cleanup").apply { isDaemon = true }.start()
        }
    }
    private fun finish(p: Pending, saved: Boolean, error: String?) {
        if (!p.completed.compareAndSet(false, true)) return
        p.bytes = ByteArray(0)
        android.os.Handler(android.os.Looper.getMainLooper()).post {
            if (pending === p) pending = null
            if (!p.pickerLaunched) requests.remove(p.code)
            if (saved) p.result.success(true) else if (error == null) p.result.success(false)
            else p.result.error(error, "The export save could not be confirmed.", null)
        }
    }
}
