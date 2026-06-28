package com.example.projectuastaskmanagement

import android.app.Activity
import android.content.Intent
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private var pendingSoundResult: MethodChannel.Result? = null
    private var pendingPhotoResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            REMINDER_SOUND_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickMp3Sound" -> openMp3Picker(result)
                else -> result.notImplemented()
            }
        }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PROFILE_PHOTO_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "pickProfilePhoto" -> openProfilePhotoPicker(result)
                else -> result.notImplemented()
            }
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == PICK_MP3_REQUEST_CODE) {
            handleMp3PickerResult(resultCode, data)
            return
        }

        if (requestCode == PICK_PROFILE_PHOTO_REQUEST_CODE) {
            handleProfilePhotoPickerResult(resultCode, data)
            return
        }

        super.onActivityResult(requestCode, resultCode, data)
    }

    private fun openMp3Picker(result: MethodChannel.Result) {
        if (pendingSoundResult != null || pendingPhotoResult != null) {
            result.error(
                "PICKER_ACTIVE",
                "Pemilih suara masih terbuka.",
                null
            )
            return
        }

        pendingSoundResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/mpeg"
            putExtra(
                Intent.EXTRA_MIME_TYPES,
                arrayOf("audio/mpeg", "audio/mp3")
            )
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            addFlags(Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
        }

        try {
            startActivityForResult(intent, PICK_MP3_REQUEST_CODE)
        } catch (error: Exception) {
            pendingSoundResult = null
            result.error(
                "PICKER_UNAVAILABLE",
                "Pemilih audio tidak tersedia.",
                error.localizedMessage
            )
        }
    }

    private fun openProfilePhotoPicker(result: MethodChannel.Result) {
        if (pendingSoundResult != null || pendingPhotoResult != null) {
            result.error(
                "PICKER_ACTIVE",
                "Pemilih file masih terbuka.",
                null
            )
            return
        }

        pendingPhotoResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "image/*"
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }

        try {
            startActivityForResult(intent, PICK_PROFILE_PHOTO_REQUEST_CODE)
        } catch (error: Exception) {
            pendingPhotoResult = null
            result.error(
                "PICKER_UNAVAILABLE",
                "Pemilih foto tidak tersedia.",
                error.localizedMessage
            )
        }
    }

    private fun handleMp3PickerResult(resultCode: Int, data: Intent?) {
        val result = pendingSoundResult ?: return
        pendingSoundResult = null

        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }

        val uri = data?.data
        if (uri == null) {
            result.success(null)
            return
        }

        val name = displayName(uri)
        val durationMs = readDurationMs(uri)
        if (!isMp3(uri, name)) {
            result.error(
                "UNSUPPORTED_SOUND",
                "Pilih file MP3 untuk suara notifikasi.",
                null
            )
            return
        }

        try {
            contentResolver.takePersistableUriPermission(
                uri,
                Intent.FLAG_GRANT_READ_URI_PERMISSION
            )
        } catch (_: SecurityException) {
            // Some providers already grant enough read access without persistence.
        }

        result.success(
            mapOf(
                "uri" to uri.toString(),
                "name" to (name ?: "Suara pilihan"),
                "durationMs" to (durationMs ?: 0L)
            )
        )
    }

    private fun handleProfilePhotoPickerResult(resultCode: Int, data: Intent?) {
        val result = pendingPhotoResult ?: return
        pendingPhotoResult = null

        if (resultCode != Activity.RESULT_OK) {
            result.success(null)
            return
        }

        val uri = data?.data
        if (uri == null) {
            result.success(null)
            return
        }

        val name = displayName(uri)
        if (!isImage(uri, name)) {
            result.error(
                "UNSUPPORTED_IMAGE",
                "Pilih file gambar untuk foto profil.",
                null
            )
            return
        }

        try {
            val savedPath = copyProfilePhoto(uri, name)
            result.success(
                mapOf(
                    "path" to savedPath,
                    "name" to (name ?: "Foto profil")
                )
            )
        } catch (error: Exception) {
            result.error(
                "PHOTO_SAVE_FAILED",
                "Foto profil belum bisa disimpan.",
                error.localizedMessage
            )
        }
    }

    private fun copyProfilePhoto(uri: Uri, displayName: String?): String {
        val extension = imageExtension(uri, displayName)
        val profileDir = File(filesDir, "profile").apply { mkdirs() }
        profileDir
            .listFiles()
            ?.filter { it.name.startsWith("profile_photo.") }
            ?.forEach { it.delete() }

        val target = File(profileDir, "profile_photo.$extension")
        val inputStream = contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Image stream is unavailable.")

        inputStream.use { input ->
            target.outputStream().use { output ->
                input.copyTo(output)
            }
        }

        return target.absolutePath
    }

    private fun readDurationMs(uri: Uri): Long? {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(this, uri)
            retriever
                .extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)
                ?.toLongOrNull()
        } catch (_: Exception) {
            null
        } finally {
            try {
                retriever.release()
            } catch (_: Exception) {
                // Ignore release failures; metadata is only used for TTS delay.
            }
        }
    }

    private fun isMp3(uri: Uri, displayName: String?): Boolean {
        val mimeType = contentResolver.getType(uri)?.lowercase()
        val normalizedName = displayName?.lowercase()

        return mimeType == "audio/mpeg" ||
            mimeType == "audio/mp3" ||
            normalizedName?.endsWith(".mp3") == true
    }

    private fun isImage(uri: Uri, displayName: String?): Boolean {
        val mimeType = contentResolver.getType(uri)?.lowercase()
        val normalizedName = displayName?.lowercase()

        return mimeType?.startsWith("image/") == true ||
            normalizedName?.endsWith(".jpg") == true ||
            normalizedName?.endsWith(".jpeg") == true ||
            normalizedName?.endsWith(".png") == true ||
            normalizedName?.endsWith(".webp") == true ||
            normalizedName?.endsWith(".heic") == true
    }

    private fun imageExtension(uri: Uri, displayName: String?): String {
        val nameExtension = displayName
            ?.substringAfterLast('.', "")
            ?.lowercase()
            ?.takeIf {
                it == "jpg" ||
                    it == "jpeg" ||
                    it == "png" ||
                    it == "webp" ||
                    it == "heic"
            }

        if (nameExtension != null) {
            return if (nameExtension == "jpeg") "jpg" else nameExtension
        }

        val mimeExtension = MimeTypeMap
            .getSingleton()
            .getExtensionFromMimeType(contentResolver.getType(uri))
            ?.lowercase()

        return when (mimeExtension) {
            "jpeg" -> "jpg"
            "jpg", "png", "webp", "heic" -> mimeExtension
            else -> "jpg"
        }
    }

    private fun displayName(uri: Uri): String? {
        return contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null
        )?.use { cursor ->
            val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
            if (nameIndex >= 0 && cursor.moveToFirst()) {
                cursor.getString(nameIndex)
            } else {
                null
            }
        }
    }

    companion object {
        private const val REMINDER_SOUND_CHANNEL =
            "campusflow_notes/reminder_sound"
        private const val PROFILE_PHOTO_CHANNEL =
            "campusflow_notes/profile_photo"
        private const val PICK_MP3_REQUEST_CODE = 7231
        private const val PICK_PROFILE_PHOTO_REQUEST_CODE = 7232
    }
}
