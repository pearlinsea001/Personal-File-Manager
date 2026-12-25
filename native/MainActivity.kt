package com.personal.personal_file_manager

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.os.StatFs
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "files/native").setMethodCallHandler { call, result ->
            if (call.method == "thumb") {
                Thread {
                    val bytes = try { thumb(call.argument<String>("path")!!) } catch (e: Exception) { null }
                    runOnUiThread { result.success(bytes) }
                }.start()
                return@setMethodCallHandler
            }
            try {
                val path = call.argument<String>("path")!!
                when (call.method) {
                    "space" -> StatFs(path).let { result.success(listOf(it.totalBytes, it.availableBytes)) }
                    "recent" -> result.success(recent(call.argument<Int>("days")!!))
                    "pages" -> result.success(pdf(path) { it.pageCount })
                    "page" -> result.success(pdf(path) { r ->
                        r.openPage(call.argument<Int>("page")!!).use { p ->
                            val b = Bitmap.createBitmap(1080, 1080 * p.height / p.width, Bitmap.Config.ARGB_8888)
                            b.eraseColor(Color.WHITE)
                            p.render(b, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            val out = ByteArrayOutputStream()
                            b.compress(Bitmap.CompressFormat.PNG, 100, out)
                            b.recycle()
                            out.toByteArray()
                        }
                    })
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("native", e.message, null)
            }
        }
    }

    private fun recent(days: Int): List<String> {
        val since = System.currentTimeMillis() / 1000 - days * 86400L
        val out = mutableListOf<String>()
        contentResolver.query(android.provider.MediaStore.Files.getContentUri("external"),
            arrayOf("_data"), "date_added >= ?", arrayOf(since.toString()), "date_added DESC")?.use { c ->
            while (c.moveToNext() && out.size < 500) c.getString(0)?.let { if (!it.contains("/.")) out.add(it) }
        }
        return out
    }

    private fun thumb(path: String): ByteArray? {
        val m = android.media.MediaMetadataRetriever()
        try {
            m.setDataSource(path)
            m.embeddedPicture?.let { return it }
            val f = m.getFrameAtTime(0) ?: return null
            val out = ByteArrayOutputStream()
            Bitmap.createScaledBitmap(f, 320, 320 * f.height / f.width, true).compress(Bitmap.CompressFormat.JPEG, 80, out)
            return out.toByteArray()
        } finally {
            m.release()
        }
    }

    private fun <T> pdf(path: String, use: (PdfRenderer) -> T): T =
        ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use(use)
        }
}
