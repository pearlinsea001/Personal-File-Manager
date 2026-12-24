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
            try {
                val path = call.argument<String>("path")!!
                when (call.method) {
                    "space" -> StatFs(path).let { result.success(listOf(it.totalBytes, it.availableBytes)) }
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

    private fun <T> pdf(path: String, use: (PdfRenderer) -> T): T =
        ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use(use)
        }
}
