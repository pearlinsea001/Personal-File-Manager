package com.personal.personal_file_manager

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.os.ParcelFileDescriptor
import android.os.StatFs
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File

class MainActivity : AudioServiceActivity() {
    private val pool = java.util.concurrent.Executors.newFixedThreadPool(3)

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        ShareService.register(applicationContext, engine.dartExecutor.binaryMessenger)
        MethodChannel(engine.dartExecutor.binaryMessenger, "files/native").setMethodCallHandler { call, result ->
            if (call.method == "volume") {
                val audio = getSystemService(AUDIO_SERVICE) as android.media.AudioManager
                val stream = android.media.AudioManager.STREAM_MUSIC
                val max = audio.getStreamMaxVolume(stream)
                // Flag 0 keeps Android's volume popup hidden.
                call.argument<Double>("value")?.let { audio.setStreamVolume(stream, Math.round(it * max).toInt(), 0) }
                result.success(audio.getStreamVolume(stream).toDouble() / max)
                return@setMethodCallHandler
            }
            if (call.method == "brightness") {
                // A fresh copy makes sure Android notices the change.
                val params = android.view.WindowManager.LayoutParams()
                params.copyFrom(window.attributes)
                params.screenBrightness = call.argument<Double>("value")!!.toFloat()
                window.attributes = params
                result.success(null)
                return@setMethodCallHandler
            }
            if (call.method == "light") {
                val now = android.provider.Settings.System.getInt(contentResolver, android.provider.Settings.System.SCREEN_BRIGHTNESS, 128)
                result.success((now / 255.0).coerceIn(0.0, 1.0))
                return@setMethodCallHandler
            }
            if (call.method in listOf("frame", "info", "durations")) {
                val path = call.argument<String>("path")!!
                pool.execute {
                    val value: Any? = try {
                        when (call.method) {
                            "frame" -> frame(path, call.argument<Int>("ms")!!.toLong(), call.argument<Int>("width")!!)
                            "info" -> info(path)
                            else -> durations()
                        }
                    } catch (e: Exception) { null }
                    runOnUiThread { result.success(value) }
                }
                return@setMethodCallHandler
            }
            if (call.method == "scan") {
                val list = call.argument<List<String>>("paths")!!
                if (list.isNotEmpty()) android.media.MediaScannerConnection.scanFile(this, list.toTypedArray(), null, null)
                result.success(null)
                return@setMethodCallHandler
            }
            if (call.method == "index") {
                pool.execute {
                    val out = mutableListOf<String>()
                    try {
                        trimThumbs()
                        contentResolver.query(android.provider.MediaStore.Files.getContentUri("external"),
                            arrayOf("_data"), null, null, "date_modified DESC")?.use { c ->
                            while (c.moveToNext()) c.getString(0)?.let { out.add(it) }
                        }
                        runOnUiThread { result.success(out) }
                    } catch (e: Exception) {
                        runOnUiThread { result.error("index", e.message, null) }
                    }
                }
                return@setMethodCallHandler
            }
            if (call.method == "thumb") {
                pool.execute {
                    val bytes = try { cachedThumb(call.argument<String>("path")!!) } catch (e: Exception) { null }
                    runOnUiThread { result.success(bytes) }
                }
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

    private fun thumbDir() = File(cacheDir, "thumbs").apply { mkdirs() }

    /** Thumbnails are saved, so each is made only once. */
    private fun cachedThumb(path: String): ByteArray? {
        val source = File(path)
        val key = java.security.MessageDigest.getInstance("MD5")
            .digest("$path|${source.lastModified()}|${source.length()}".toByteArray())
            .joinToString("") { "%02x".format(it) }
        val saved = File(thumbDir(), key)
        if (saved.exists()) return saved.readBytes()
        return thumb(path)?.also { saved.writeBytes(it) }
    }

    private fun trimThumbs() {
        val files = thumbDir().listFiles() ?: return
        var total = files.sumOf { it.length() }
        for (f in files.sortedBy { it.lastModified() }) {
            if (total <= 200L * 1024 * 1024) break
            total -= f.length()
            f.delete()
        }
    }

    private fun apkIcon(path: String): ByteArray? {
        val info = packageManager.getPackageArchiveInfo(path, 0)?.applicationInfo ?: return null
        info.sourceDir = path
        info.publicSourceDir = path
        val icon = info.loadIcon(packageManager)
        val bitmap = Bitmap.createBitmap(192, 192, Bitmap.Config.ARGB_8888)
        icon.setBounds(0, 0, 192, 192)
        icon.draw(android.graphics.Canvas(bitmap))
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun thumb(path: String): ByteArray? {
        val ext = path.substringAfterLast('.').lowercase()
        if (ext == "apk") return apkIcon(path)
        if (ext in listOf("jpg", "jpeg", "png", "gif", "webp", "bmp", "heic")) return image(path)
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

    private fun image(path: String): ByteArray? {
        val size = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
        android.graphics.BitmapFactory.decodeFile(path, size)
        val sample = maxOf(1, minOf(size.outWidth, size.outHeight) / 320)
        val bitmap = if (android.os.Build.VERSION.SDK_INT >= 28) {
            android.graphics.ImageDecoder.decodeBitmap(android.graphics.ImageDecoder.createSource(File(path))) { d, _, _ ->
                d.setTargetSampleSize(sample)
                d.allocator = android.graphics.ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } else {
            android.graphics.BitmapFactory.decodeFile(path, android.graphics.BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: return null
        val out = ByteArrayOutputStream()
        bitmap.compress(Bitmap.CompressFormat.JPEG, 80, out)
        bitmap.recycle()
        return out.toByteArray()
    }

    private fun frame(path: String, ms: Long, width: Int): ByteArray? {
        val m = android.media.MediaMetadataRetriever()
        try {
            m.setDataSource(path)
            var b = m.getFrameAtTime(ms * 1000, android.media.MediaMetadataRetriever.OPTION_CLOSEST) ?: return null
            if (width > 0) b = Bitmap.createScaledBitmap(b, width, width * b.height / b.width, true)
            val out = ByteArrayOutputStream()
            b.compress(Bitmap.CompressFormat.JPEG, 92, out)
            return out.toByteArray()
        } finally {
            m.release()
        }
    }

    private fun durations(): Map<String, Int> {
        val out = HashMap<String, Int>()
        contentResolver.query(android.provider.MediaStore.Video.Media.EXTERNAL_CONTENT_URI,
            arrayOf("_data", "duration"), null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val path = c.getString(0) ?: continue
                if (!c.isNull(1)) out[path] = c.getInt(1)
            }
        }
        return out
    }

    private fun info(path: String): Map<String, String> {
        val out = LinkedHashMap<String, String>()
        val ext = path.substringAfterLast('.').lowercase()
        android.webkit.MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)?.let { out["MIME type"] = it }
        if (ext in listOf("jpg", "jpeg", "png", "gif", "webp", "bmp", "heic")) {
            val o = android.graphics.BitmapFactory.Options().apply { inJustDecodeBounds = true }
            android.graphics.BitmapFactory.decodeFile(path, o)
            out["Dimensions"] = "${o.outWidth} x ${o.outHeight}"
            val x = android.media.ExifInterface(path)
            for ((tag, label) in listOf("DateTime" to "Taken", "Make" to "Camera maker", "Model" to "Camera model",
                "FNumber" to "Aperture", "ExposureTime" to "Exposure (s)", "ISOSpeedRatings" to "ISO",
                "FocalLength" to "Focal length", "Flash" to "Flash", "Orientation" to "Orientation", "Software" to "Software")) {
                x.getAttribute(tag)?.let { out[label] = it }
            }
            val gps = FloatArray(2)
            if (x.getLatLong(gps)) out["GPS"] = "${gps[0]}, ${gps[1]}"
            return out
        }
        val m = android.media.MediaMetadataRetriever()
        try {
            m.setDataSource(path)
            for ((key, label) in listOf(9 to "Duration (ms)", 18 to "Width", 19 to "Height", 24 to "Rotation",
                20 to "Bit rate", 25 to "Frame rate", 7 to "Title", 2 to "Artist", 1 to "Album", 6 to "Genre", 5 to "Date")) {
                m.extractMetadata(key)?.let { out[label] = it }
            }
        } catch (e: Exception) {
        } finally {
            m.release()
        }
        return out
    }

    private fun <T> pdf(path: String, use: (PdfRenderer) -> T): T =
        ParcelFileDescriptor.open(File(path), ParcelFileDescriptor.MODE_READ_ONLY).use { fd ->
            PdfRenderer(fd).use(use)
        }
}
