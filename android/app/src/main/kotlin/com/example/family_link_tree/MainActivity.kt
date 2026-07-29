package com.example.family_link_tree

import android.app.Activity
import android.app.DownloadManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.familylink/file_import"
    private val FILE_PICK_REQUEST = 1001
    private var pendingFilePath: String? = null
    private var pickFileResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        android.util.Log.d("FamilyLink", "onNewIntent action=${intent.action} data=${intent.data}")
        handleIntent(intent)
        flutterEngine?.dartExecutor?.binaryMessenger?.let { messenger ->
            if (pendingFilePath != null) {
                android.util.Log.d("FamilyLink", "Sending file to Flutter: $pendingFilePath")
                MethodChannel(messenger, CHANNEL).invokeMethod(
                    "onFileReceived", pendingFilePath
                )
                pendingFilePath = null
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPendingFile" -> {
                        result.success(pendingFilePath)
                        pendingFilePath = null
                    }
                    "pickFile" -> {
                        // Launch Android's native file picker.
                        // We store the result callback so we can
                        // return the file path in onActivityResult.
                        pickFileResult = result
                        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
                            type = "*/*"
                            addCategory(Intent.CATEGORY_OPENABLE)
                        }
                        startActivityForResult(
                            Intent.createChooser(intent, "Select a FamilyLink file"),
                            FILE_PICK_REQUEST
                        )
                    }
                    "openDownloads" -> {
                        try {
                            val intent = Intent(
                                DownloadManager.ACTION_VIEW_DOWNLOADS
                            ).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("UNAVAILABLE",
                                "Could not open Downloads", null)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// Called when the user selects a file from the native picker.
    override fun onActivityResult(
        requestCode: Int, resultCode: Int, data: Intent?
    ) {
        super.onActivityResult(requestCode, resultCode, data)

        if (requestCode != FILE_PICK_REQUEST) return

        if (resultCode != Activity.RESULT_OK || data?.data == null) {
            // User cancelled — return null to Flutter.
            pickFileResult?.success(null)
            pickFileResult = null
            return
        }

        val uri = data.data!!
        try {
            // Copy file to cache so Flutter can access it via path.
            val inputStream = contentResolver.openInputStream(uri) ?: run {
                pickFileResult?.error("READ_ERROR", "Cannot read file", null)
                pickFileResult = null
                return
            }
            val tempFile = File(cacheDir, "picked.familylink")
            FileOutputStream(tempFile).use { output ->
                inputStream.copyTo(output)
            }
            pickFileResult?.success(tempFile.absolutePath)
        } catch (e: Exception) {
            pickFileResult?.error("ERROR", e.message, null)
        }
        pickFileResult = null
    }

    /// Handles .familylink files opened from external apps.
    private fun handleIntent(intent: Intent?) {
        android.util.Log.d("FamilyLink", "handleIntent action=${intent?.action} data=${intent?.data} type=${intent?.type}")
        if (intent?.action != Intent.ACTION_VIEW) return
        val uri: Uri = intent.data ?: return
        try {
            val fileName = getFileName(uri) ?: ""
            android.util.Log.d("FamilyLink", "fileName='$fileName' uri=$uri")
            // Don't check filename — WhatsApp renames files to
            // DOC-YYYYMMDD-WAxxxx. stripping the extension.
            // Instead we copy the file and let Flutter validate
            // the JSON content to confirm it's a FamilyLink export.
            val inputStream = contentResolver.openInputStream(uri) ?: run {
                android.util.Log.e("FamilyLink", "Cannot open input stream")
                return
            }
            val tempFile = File(cacheDir, "import.familylink")
            FileOutputStream(tempFile).use { output ->
                inputStream.copyTo(output)
            }
            pendingFilePath = tempFile.absolutePath
            android.util.Log.d("FamilyLink", "pendingFilePath=$pendingFilePath")
        } catch (e: Exception) {
            android.util.Log.e("FamilyLink", "Error in handleIntent: ${e.message}")
            e.printStackTrace()
        }
    }

    private fun getFileName(uri: Uri): String? {
        if (uri.scheme == "content") {
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(
                        android.provider.OpenableColumns.DISPLAY_NAME)
                    if (nameIndex >= 0) return cursor.getString(nameIndex)
                }
            }
        }
        return uri.path?.substringAfterLast('/')
    }
}
