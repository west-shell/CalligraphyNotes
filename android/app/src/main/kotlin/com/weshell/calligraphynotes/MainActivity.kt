package com.weshell.calligraphynotes

import android.content.ContentUris
import android.content.ContentValues
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.RenderMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.OutputStream

class MainActivity: FlutterActivity() {
    // WSA 的 SurfaceView 缓冲队列有概率卡住（弹窗动画冻结直到点击），
    // TextureView 走普通纹理合成路径绕开该竞态
    override fun getRenderMode(): RenderMode = RenderMode.texture

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "calligraphynotes/works")
            .setMethodCallHandler { call, result ->
                handleWorksCall(call, result)
            }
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
