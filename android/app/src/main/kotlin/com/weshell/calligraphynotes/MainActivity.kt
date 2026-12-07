package com.weshell.calligraphynotes

import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.OutputStream

class MainActivity: FlutterActivity() {
    // WSA 的 SurfaceView 缓冲队列有概率卡住（弹窗动画冻结直到点击），
    // TextureView 走普通纹理合成路径绕开该竞态
    override fun getRenderMode(): RenderMode = RenderMode.texture

    private var pendingFontResult: MethodChannel.Result? = null
    private var cachedFontsDir: File? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calligraphynotes/works")
            .setMethodCallHandler { call, result ->
                handleWorksCall(call, result)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calligraphynotes/fonts")
            .setMethodCallHandler { call, result ->
                handleFontsCall(call, result)
            }
    }

    /// fonts 通道：pickFont / getFontsDir
    private fun handleFontsCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getFontsDir" -> result.success(fontsDir().absolutePath)
            "pickFont" -> pickFont(result)
            else -> result.notImplemented()
        }
    }

    /// 自定义字体目录（files/custom_fonts）
    private fun fontsDir(): File {
        if (cachedFontsDir == null) {
            cachedFontsDir = File(filesDir, "custom_fonts").apply { mkdirs() }
        }
        return cachedFontsDir!!
    }

    /// 系统文件选择器批量挑选 ttf/otf，复制进字体目录
    private fun pickFont(result: MethodChannel.Result) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                "font/ttf", "font/otf", "font/sfnt", "font/collection",
                "application/x-font-ttf", "application/x-font-otf",
                "application/font-sfnt", "application/vnd.ms-opentype",
                "application/octet-stream"))
        }
        pendingFontResult = result
        startActivityForResult(intent, 4242)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != 4242) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val result = pendingFontResult ?: return
        pendingFontResult = null
        // 单选 data，多选走 clipData，统一收集
        val uris = mutableListOf<Uri>()
        data?.data?.let { uris.add(it) }
        data?.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) {
                uris.add(clip.getItemAt(i).uri)
            }
        }
        if (resultCode != RESULT_OK || uris.isEmpty()) {
            result.success(null) // 用户取消
            return
        }
        Thread {
            val main = Handler(Looper.getMainLooper())
            try {
                val list = mutableListOf<Map<String, String>>()
                for (uri in uris) {
                    try {
                        val name = queryDisplayName(uri) ?: continue
                        val safeName = sanitizeFontName(name)
                        // 先落临时名，避免复制阶段覆盖已有字体；
                        // Dart 校验/查重通过后原子改名为正式文件
                        val staged = File(fontsDir(), ".tmp_import_${list.size}_$safeName")
                        val input = contentResolver.openInputStream(uri) ?: continue
                        input.use { src ->
                            staged.outputStream().use { src.copyTo(it) }
                        }
                        list.add(mapOf("path" to staged.absolutePath, "name" to safeName))
                    } catch (e: Exception) {
                        // 单个文件失败跳过，继续处理其余
                    }
                }
                main.post { result.success(list) }
            } catch (e: Exception) {
                main.post { result.error("pick_failed", e.message, null) }
            }
        }.start()
    }

    /// SAF 查询选中文件的显示名
    private fun queryDisplayName(uri: Uri): String? {
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val idx = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) {
                        return cursor.getString(idx)
                    }
                }
            }
        return null
    }

    /// 规范字体文件名：去除非法字符、保证 ttf/otf 扩展、限制长度
    private fun sanitizeFontName(name: String): String {
        var n = name.replace(Regex("[\\\\/:*?\"<>|]"), "_").trim()
        if (n.isEmpty()) {
            n = "custom"
        }
        val lower = n.lowercase()
        if (!lower.endsWith(".ttf") && !lower.endsWith(".otf")) {
            n = "$n.ttf"
        }
        if (n.length > 100) {
            val ext = n.substring(n.length - 4)
            n = n.substring(0, 96) + ext
        }
        return n
    }

    /// works 通道：saveImage / listWorks / deleteWork / exportToLocal
    private fun handleWorksCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveImage" -> saveImage(call, result)
            "listWorks" -> listWorks(result)
            "deleteWork" -> deleteWork(call, result)
            "exportToLocal" -> exportToLocal(call, result)
            else -> result.notImplemented()
        }
    }

    /// 导出图片：Dart 侧渲染 PNG 字节，这里写入 MediaStore 相册
    private fun saveImage(call: MethodCall, result: MethodChannel.Result) {
        val bytes: ByteArray? = call.argument<ByteArray>("bytes")
        val name: String? = call.argument<String>("name")
        if (bytes == null || name == null) {
            result.error("bad_args", "bytes/name required", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "仅支持 Android 10 及以上系统", null)
            return
        }
        Thread {
            val main = Handler(Looper.getMainLooper())
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, name)
                    put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                    put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/CalligraphyNotes")
                }
                val uri: Uri = contentResolver.insert(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values
                ) ?: throw IllegalStateException("MediaStore insert 失败")
                val out: OutputStream = contentResolver.openOutputStream(uri)
                    ?: throw IllegalStateException("打开输出流失败")
                out.use { it.write(bytes) }
                main.post { result.success(uri.toString()) }
            } catch (e: Exception) {
                main.post { result.error("save_failed", e.message, null) }
            }
        }.start()
    }

    /// 列出 Pictures/CalligraphyNotes 下全部作品（按时间倒序）
    private fun listWorks(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "仅支持 Android 10 及以上系统", null)
            return
        }
        Thread {
            val main = Handler(Looper.getMainLooper())
            try {
                val list = mutableListOf<Map<String, Any>>()
                val projection = arrayOf(
                    MediaStore.Images.Media._ID,
                    MediaStore.Images.Media.DISPLAY_NAME,
                    MediaStore.Images.Media.DATA,
                    MediaStore.Images.Media.DATE_ADDED,
                    MediaStore.Images.Media.SIZE
                )
                val selection = "${MediaStore.Images.Media.RELATIVE_PATH} LIKE ?"
                val args = arrayOf("Pictures/CalligraphyNotes%")
                contentResolver.query(
                    MediaStore.Images.Media.EXTERNAL_CONTENT_URI,
                    projection, selection, args,
                    "${MediaStore.Images.Media.DATE_ADDED} DESC"
                )?.use { cursor ->
                    val idCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
                    val nameCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
                    val dataCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATA)
                    val dateCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_ADDED)
                    val sizeCol = cursor.getColumnIndexOrThrow(MediaStore.Images.Media.SIZE)
                    while (cursor.moveToNext()) {
                        val id = cursor.getLong(idCol)
                        val uri = ContentUris.withAppendedId(
                            MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)
                        list.add(mapOf(
                            "uri" to uri.toString(),
                            "name" to (cursor.getString(nameCol) ?: ""),
                            "path" to (cursor.getString(dataCol) ?: ""),
                            "dateMs" to cursor.getLong(dateCol) * 1000L,
                            "size" to cursor.getLong(sizeCol)
                        ))
                    }
                }
                main.post { result.success(list) }
            } catch (e: Exception) {
                main.post { result.error("list_failed", e.message, null) }
            }
        }.start()
    }

    /// 删除单个作品（MediaStore 记录 + 文件）
    private fun deleteWork(call: MethodCall, result: MethodChannel.Result) {
        val uri: String? = call.argument<String>("uri")
        if (uri == null) {
            result.error("bad_args", "uri required", null)
            return
        }
        Thread {
            val main = Handler(Looper.getMainLooper())
            try {
                val count = contentResolver.delete(Uri.parse(uri), null, null)
                main.post { result.success(count) }
            } catch (e: Exception) {
                main.post { result.error("delete_failed", e.message, null) }
            }
        }.start()
    }

    /// 导出作品到本地下载目录 Download/CalligraphyNotes（MediaStore 复制一份）
    private fun exportToLocal(call: MethodCall, result: MethodChannel.Result) {
        val uri: String? = call.argument<String>("uri")
        val name: String? = call.argument<String>("name")
        if (uri == null || name == null) {
            result.error("bad_args", "uri/name required", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("unsupported", "仅支持 Android 10 及以上系统", null)
            return
        }
        Thread {
            val main = Handler(Looper.getMainLooper())
            try {
                val values = ContentValues().apply {
                    put(MediaStore.Downloads.DISPLAY_NAME, name)
                    put(MediaStore.Downloads.MIME_TYPE, "image/png")
                    put(MediaStore.Downloads.RELATIVE_PATH, "Download/CalligraphyNotes")
                    put(MediaStore.Downloads.IS_PENDING, 1)
                }
                val target: Uri = contentResolver.insert(
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI, values
                ) ?: throw IllegalStateException("MediaStore insert 失败")
                val input = contentResolver.openInputStream(Uri.parse(uri))
                    ?: throw IllegalStateException("打开源文件失败")
                val out = contentResolver.openOutputStream(target)
                    ?: throw IllegalStateException("打开输出流失败")
                out.use { o -> input.use { it.copyTo(o) } }
                values.clear()
                values.put(MediaStore.Downloads.IS_PENDING, 0)
                contentResolver.update(target, values, null, null)
                main.post { result.success("Download/CalligraphyNotes/$name") }
            } catch (e: Exception) {
                main.post { result.error("export_failed", e.message, null) }
            }
        }.start()
    }
}
