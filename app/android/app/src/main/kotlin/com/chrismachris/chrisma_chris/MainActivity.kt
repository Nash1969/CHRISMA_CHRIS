package com.chrismachris.chrisma_chris

import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Hosts Flutter plus one small channel ("chrisma/platform") for things no plugin is needed for:
 *  - shareText / shareImage: Android's share sheet (ACTION_SEND). Images are written to the app's private cache and
 *    shared through this app's own FileProvider with a temporary read grant; nothing is stored publicly.
 *  - openAppSettings: lets a user who denied the camera turn it back on for QR scanning.
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "chrisma/platform").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "shareText" -> {
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                            call.argument<String>("subject")?.let { putExtra(Intent.EXTRA_SUBJECT, it) }
                        }
                        startActivity(Intent.createChooser(send, call.argument<String>("title")))
                        result.success(true)
                    }
                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("png") ?: return@setMethodCallHandler result.error("args", "png missing", null)
                        val dir = File(cacheDir, "share").apply { mkdirs() }
                        val file = File(dir, "chrisma-invitation.png").apply { writeBytes(bytes) }
                        val uri: Uri = FileProvider.getUriForFile(this, "$packageName.share", file)
                        val send = Intent(Intent.ACTION_SEND).apply {
                            type = "image/png"
                            putExtra(Intent.EXTRA_STREAM, uri)
                            putExtra(Intent.EXTRA_TEXT, call.argument<String>("text"))
                            clipData = ClipData.newRawUri("", uri)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        }
                        startActivity(Intent.createChooser(send, call.argument<String>("title")))
                        result.success(true)
                    }
                    "openAppSettings" -> {
                        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("platform", e.message, null)
            }
        }
    }
}
