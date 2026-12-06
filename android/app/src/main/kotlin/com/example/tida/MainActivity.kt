package com.example.tida

import android.graphics.BitmapFactory
import android.os.StatFs
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val recognizer by lazy { TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS) }
    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "tida/local").setMethodCallHandler { call, result ->
            when (call.method) {
                "fileMetadata" -> {
                    val path = call.arguments as String
                    Thread {
                        val fields = runCatching {
                            val exif = android.media.ExifInterface(path)
                            listOf("Make", "Model", "Software", "ExposureTime", "FNumber")
                                .associateWith { exif.getAttribute(it) }
                        }.getOrNull()
                        runOnUiThread { result.success(fields) }
                    }.start()
                }
                "trashSupported" -> result.success(android.os.Build.VERSION.SDK_INT >= 30)
                "storage" -> {
                    val volume = StatFs(filesDir.absolutePath)
                    result.success(listOf(volume.totalBytes, volume.availableBytes))
                }
                "ocr" -> {
                    val bytes = call.arguments as ByteArray
                    val bitmap = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                    if (bitmap == null) result.success(null)
                    else recognizer.process(InputImage.fromBitmap(bitmap, 0))
                        .addOnSuccessListener { text ->
                            result.success(text.textBlocks.flatMap { it.lines }.mapNotNull { line ->
                                line.boundingBox?.let { box -> listOf(line.text, box.top.toDouble()/bitmap.height, box.bottom.toDouble()/bitmap.height) }
                            })
                        }.addOnFailureListener { result.success(null) }
                        .addOnCompleteListener { bitmap.recycle() }
                }
                else -> result.notImplemented()
            }
        }
    }
}
