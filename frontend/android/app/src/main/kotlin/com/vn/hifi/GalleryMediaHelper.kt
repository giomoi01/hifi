package com.vn.hifi

import android.Manifest
import android.app.Activity
import android.app.RecoverableSecurityException
import android.content.ContentResolver
import android.content.ContentUris
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.util.Size
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Handles native MediaStore gallery queries, SAF document picking,
 * OS-confirmed original deletion, and unhide restoration.
 */
class GalleryMediaHelper(private val activity: Activity) {
    private val executor = Executors.newFixedThreadPool(2)
    private val shareExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())

    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingSafResult: MethodChannel.Result? = null
    private var pendingDeleteResult: MethodChannel.Result? = null
    private var pendingLegacyDeleteUris: List<Uri> = emptyList()
    private var pendingLegacyDeleteIndex: Int = 0
    private val pendingSharedFiles = ArrayList<Map<String, Any?>>()

    companion object {
        private const val REQ_MEDIA_PERMISSION = 4201
        private const val REQ_SAF_PICK = 4202
        private const val REQ_DELETE_MEDIA = 4203
    }

    fun handleIncomingShareIntent(intent: Intent?) {
        val action = intent?.action ?: return
        if (action != Intent.ACTION_SEND && action != Intent.ACTION_SEND_MULTIPLE) return
        val uris = ArrayList<Uri>()
        @Suppress("DEPRECATION")
        if (action == Intent.ACTION_SEND) {
            (intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM))?.let { uris.add(it) }
        } else {
            intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.addAll(it) }
        }
        intent.action = null
        if (uris.isEmpty() || shareExecutor.isShutdown) return

        shareExecutor.execute {
            val resolver = activity.contentResolver
            for (uri in uris) {
                runCatching {
                    var displayName = "shared_file"
                    resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                        if (c.moveToFirst()) {
                            displayName = c.getStringOrNull(OpenableColumns.DISPLAY_NAME) ?: displayName
                        }
                    }
                    val mimeType = resolver.getType(uri) ?: "application/octet-stream"
                    val tempPath = copyStreamToCache(uri, displayName, prefix = "share_incoming_")
                    val entry = mapOf(
                        "tempPath" to tempPath,
                        "displayName" to displayName,
                        "mimeType" to mimeType,
                        "sizeBytes" to File(tempPath).length(),
                    )
                    synchronized(pendingSharedFiles) { pendingSharedFiles.add(entry) }
                }
            }
        }
    }

    fun consumePendingSharedFiles(result: MethodChannel.Result) {
        if (shareExecutor.isShutdown) {
            postSuccess(result, emptyList<Map<String, Any?>>())
            return
        }
        shareExecutor.execute {
            val snapshot = synchronized(pendingSharedFiles) {
                val copy = ArrayList(pendingSharedFiles)
                pendingSharedFiles.clear()
                copy
            }
            postSuccess(result, snapshot)
        }
    }

    fun requestMediaPermission(type: String, result: MethodChannel.Result) {
        val perms = requiredPermissions(type)
        if (perms.all { ContextCompat.checkSelfPermission(activity, it) == PackageManager.PERMISSION_GRANTED }) {
            result.success("granted")
            return
        }
        pendingPermissionResult?.error("CANCELLED", "Superseded by new permission request.", null)
        pendingPermissionResult = result
        ActivityCompat.requestPermissions(activity, perms, REQ_MEDIA_PERMISSION)
    }

    fun onRequestPermissionsResult(
        requestCode: Int,
        grantResults: IntArray,
    ): Boolean {
        if (requestCode != REQ_MEDIA_PERMISSION) return false
        val pending = pendingPermissionResult ?: return true
        pendingPermissionResult = null
        val granted = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
        pending.success(if (granted) "granted" else "denied")
        return true
    }

    fun listGalleryAlbums(type: String, result: MethodChannel.Result) {
        executor.execute {
            try {
                val uri = mediaCollectionUri(type)
                val projection = arrayOf(
                    MediaStore.MediaColumns.BUCKET_ID,
                    MediaStore.MediaColumns.BUCKET_DISPLAY_NAME,
                )
                val counts = LinkedHashMap<String, Pair<String, Int>>()
                activity.contentResolver.query(uri, projection, null, null, null)?.use { cursor ->
                    val idIdx = cursor.getColumnIndex(MediaStore.MediaColumns.BUCKET_ID)
                    val nameIdx = cursor.getColumnIndex(MediaStore.MediaColumns.BUCKET_DISPLAY_NAME)
                    while (cursor.moveToNext()) {
                        val bucketId = if (idIdx >= 0) cursor.getString(idIdx) ?: "other" else "other"
                        val bucketName = if (nameIdx >= 0) cursor.getString(nameIdx) ?: "Khác" else "Khác"
                        val prev = counts[bucketId]
                        counts[bucketId] = Pair(prev?.first ?: bucketName, (prev?.second ?: 0) + 1)
                    }
                }
                val albums = counts.entries
                    .sortedByDescending { it.value.second }
                    .map { mapOf("id" to it.key, "name" to it.value.first, "count" to it.value.second) }
                postSuccess(result, albums)
            } catch (e: Exception) {
                postError(result, "ALBUM_QUERY_FAILED", e.message)
            }
        }
    }

    fun listGalleryMedia(
        type: String,
        albumId: String?,
        limit: Int,
        offset: Int,
        result: MethodChannel.Result,
    ) {
        executor.execute {
            try {
                val collection = mediaCollectionUri(type)
                val projection = buildMediaProjection(type)
                val selection = if (!albumId.isNullOrBlank()) "${MediaStore.MediaColumns.BUCKET_ID} = ?" else null
                val selectionArgs = if (!albumId.isNullOrBlank()) arrayOf(albumId) else null
                val sortOrder = "${MediaStore.MediaColumns.DATE_MODIFIED} DESC"
                val items = ArrayList<Map<String, Any?>>()

                activity.contentResolver.query(collection, projection, selection, selectionArgs, sortOrder)?.use { c ->
                    if (offset > 0 && !c.moveToPosition(offset - 1)) {
                        postSuccess(result, items)
                        return@execute
                    }
                    while (items.size < limit && c.moveToNext()) {
                        items.add(readMediaRow(c, collection, type))
                    }
                }
                postSuccess(result, items)
            } catch (e: Exception) {
                postError(result, "MEDIA_QUERY_FAILED", e.message)
            }
        }
    }

    fun loadGalleryThumbnail(uriString: String, size: Int, result: MethodChannel.Result) {
        executor.execute {
            try {
                val uri = Uri.parse(uriString)
                val bitmap: Bitmap? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    activity.contentResolver.loadThumbnail(uri, Size(size, size), null)
                } else {
                    val id = ContentUris.parseId(uri)
                    @Suppress("DEPRECATION")
                    MediaStore.Images.Thumbnails.getThumbnail(
                        activity.contentResolver,
                        id,
                        MediaStore.Images.Thumbnails.MINI_KIND,
                        null,
                    )
                }
                if (bitmap == null) {
                    postSuccess(result, null)
                    return@execute
                }
                val stream = ByteArrayOutputStream()
                bitmap.compress(Bitmap.CompressFormat.JPEG, 75, stream)
                bitmap.recycle()
                postSuccess(result, stream.toByteArray())
            } catch (_: Exception) {
                postSuccess(result, null)
            }
        }
    }

    fun copyUriToTemp(uriString: String, fileName: String?, result: MethodChannel.Result) {
        executor.execute {
            try {
                val path = copyStreamToCache(Uri.parse(uriString), fileName)
                postSuccess(result, path)
            } catch (e: Exception) {
                postError(result, "COPY_FAILED", e.message)
            }
        }
    }

    fun pickDocumentsWithSaf(allowMultiple: Boolean, result: MethodChannel.Result) {
        pendingSafResult?.error("CANCELLED", "Superseded by new document picker.", null)
        pendingSafResult = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "*/*"
            putExtra(Intent.EXTRA_ALLOW_MULTIPLE, allowMultiple)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
        }
        activity.startActivityForResult(intent, REQ_SAF_PICK)
    }

    fun deleteOriginalByUris(
        uris: List<String>,
        isDocument: Boolean,
        result: MethodChannel.Result,
    ) {
        if (uris.isEmpty()) {
            result.success("deleted")
            return
        }
        if (isDocument) {
            deleteSafDocuments(uris, result)
            return
        }
        val parsed = uris.mapNotNull { runCatching { Uri.parse(it) }.getOrNull() }
        if (parsed.isEmpty()) {
            result.success("deleted")
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val pi = MediaStore.createDeleteRequest(activity.contentResolver, parsed)
            pendingDeleteResult?.error("CANCELLED", "Superseded by new delete request.", null)
            pendingDeleteResult = result
            activity.startIntentSenderForResult(pi.intentSender, REQ_DELETE_MEDIA, null, 0, 0, 0)
            return
        }
        pendingDeleteResult = result
        pendingLegacyDeleteUris = parsed
        pendingLegacyDeleteIndex = 0
        deleteNextLegacyUri()
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        return when (requestCode) {
            REQ_SAF_PICK -> {
                handleSafResult(resultCode, data)
                true
            }
            REQ_DELETE_MEDIA -> {
                handleDeleteResult(resultCode)
                true
            }
            else -> false
        }
    }

    fun restoreMediaToGallery(
        tempPlainPath: String,
        displayName: String,
        mimeType: String,
        type: String,
        relativePath: String?,
        originalCreatedAt: Long?,
        result: MethodChannel.Result,
    ) {
        executor.execute {
            try {
                val restored = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    restoreViaMediaStoreQ(tempPlainPath, displayName, mimeType, type, relativePath, originalCreatedAt)
                } else {
                    restoreLegacyFile(tempPlainPath, displayName, mimeType, type, relativePath)
                }
                postSuccess(result, restored)
            } catch (e: Exception) {
                postError(result, "RESTORE_FAILED", e.message)
            }
        }
    }

    fun dispose() {
        executor.shutdownNow()
        shareExecutor.shutdownNow()
    }

    fun renderPdfPageCount(path: String, result: MethodChannel.Result) {
        executor.execute {
            try {
                val file = File(path)
                if (!file.exists()) {
                    postSuccess(result, 0)
                    return@execute
                }
                ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                    PdfRenderer(pfd).use { renderer ->
                        postSuccess(result, renderer.pageCount)
                    }
                }
            } catch (e: Exception) {
                postError(result, "PDF_ERROR", e.message)
            }
        }
    }

    fun renderPdfPage(path: String, pageIndex: Int, targetWidth: Int, result: MethodChannel.Result) {
        executor.execute {
            try {
                val file = File(path)
                if (!file.exists()) {
                    postSuccess(result, null)
                    return@execute
                }
                ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY).use { pfd ->
                    PdfRenderer(pfd).use { renderer ->
                        if (pageIndex < 0 || pageIndex >= renderer.pageCount) {
                            postSuccess(result, null)
                            return@execute
                        }
                        renderer.openPage(pageIndex).use { page ->
                            val safeWidth = targetWidth.coerceIn(360, 1800)
                            val pageWidth = page.width.coerceAtLeast(1)
                            val rawHeight = (page.height.toFloat() / pageWidth.toFloat() * safeWidth).toInt()
                            val height = rawHeight.coerceIn(1, 2800)
                            val bitmap = Bitmap.createBitmap(safeWidth, height, Bitmap.Config.ARGB_8888)
                            Canvas(bitmap).drawColor(Color.WHITE)
                            page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                            val stream = ByteArrayOutputStream()
                            bitmap.compress(Bitmap.CompressFormat.PNG, 90, stream)
                            bitmap.recycle()
                            postSuccess(result, stream.toByteArray())
                        }
                    }
                }
            } catch (e: Exception) {
                postError(result, "PDF_RENDER_FAILED", e.message)
            }
        }
    }

    private fun requiredPermissions(type: String): Array<String> {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            return when (type) {
                "video" -> arrayOf(Manifest.permission.READ_MEDIA_VIDEO)
                "image" -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES)
                else -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VIDEO)
            }
        }
        return arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
    }

    private fun mediaCollectionUri(type: String): Uri = when (type) {
        "video" -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
        else -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
    }

    private fun buildMediaProjection(type: String): Array<String> {
        val cols = mutableListOf(
            MediaStore.MediaColumns._ID,
            MediaStore.MediaColumns.DISPLAY_NAME,
            MediaStore.MediaColumns.MIME_TYPE,
            MediaStore.MediaColumns.SIZE,
            MediaStore.MediaColumns.BUCKET_DISPLAY_NAME,
            MediaStore.MediaColumns.DATE_TAKEN,
        )
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            cols.add(MediaStore.MediaColumns.RELATIVE_PATH)
        } else {
            @Suppress("DEPRECATION")
            cols.add(MediaStore.MediaColumns.DATA)
        }
        if (type == "video") {
            cols.add(MediaStore.Video.VideoColumns.DURATION)
        }
        return cols.toTypedArray()
    }

    private fun readMediaRow(c: android.database.Cursor, collection: Uri, type: String): Map<String, Any?> {
        val id = c.getLong(c.getColumnIndexOrThrow(MediaStore.MediaColumns._ID))
        val itemUri = ContentUris.withAppendedId(collection, id).toString()
        val displayName = c.getStringOrNull(MediaStore.MediaColumns.DISPLAY_NAME) ?: "media_$id"
        val mimeType = c.getStringOrNull(MediaStore.MediaColumns.MIME_TYPE)
            ?: if (type == "video") "video/mp4" else "image/jpeg"
        val sizeBytes = c.getLongOrNull(MediaStore.MediaColumns.SIZE) ?: 0L
        val albumName = c.getStringOrNull(MediaStore.MediaColumns.BUCKET_DISPLAY_NAME)
        val dateTaken = c.getLongOrNull(MediaStore.MediaColumns.DATE_TAKEN)
        val durationMs = if (type == "video") c.getLongOrNull(MediaStore.Video.VideoColumns.DURATION) else null
        val relativePath = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            c.getStringOrNull(MediaStore.MediaColumns.RELATIVE_PATH)
        } else {
            @Suppress("DEPRECATION")
            c.getStringOrNull(MediaStore.MediaColumns.DATA)?.let { File(it).parentFile?.name }
        }
        return mapOf(
            "uri" to itemUri,
            "displayName" to displayName,
            "mimeType" to mimeType,
            "sizeBytes" to sizeBytes,
            "durationMs" to durationMs,
            "relativePath" to relativePath,
            "albumName" to albumName,
            "dateTaken" to dateTaken,
        )
    }

    private fun handleSafResult(resultCode: Int, data: Intent?) {
        val pending = pendingSafResult ?: return
        pendingSafResult = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            pending.success(emptyList<Map<String, Any?>>())
            return
        }
        val uris = ArrayList<Uri>()
        data.clipData?.let { clip ->
            for (i in 0 until clip.itemCount) {
                clip.getItemAt(i).uri?.let { uris.add(it) }
            }
        } ?: data.data?.let { uris.add(it) }

        executor.execute {
            val items = uris.mapNotNull { uri -> readSafDocument(uri) }
            postSuccess(pending, items)
        }
    }

    private fun readSafDocument(uri: Uri): Map<String, Any?>? {
        val resolver = activity.contentResolver
        var displayName = "document"
        var sizeBytes = 0L
        var canDelete = false
        resolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE, DocumentsContract.Document.COLUMN_FLAGS),
            null,
            null,
            null,
        )?.use { c ->
            if (c.moveToFirst()) {
                displayName = c.getStringOrNull(OpenableColumns.DISPLAY_NAME) ?: displayName
                sizeBytes = c.getLongOrNull(OpenableColumns.SIZE) ?: 0L
                val flags = c.getLongOrNull(DocumentsContract.Document.COLUMN_FLAGS) ?: 0L
                canDelete = (flags and DocumentsContract.Document.FLAG_SUPPORTS_DELETE.toLong()) != 0L
            }
        }
        val mimeType = resolver.getType(uri) ?: "application/octet-stream"
        val relativePath = extractSafRelativePath(uri)
        val tempPath = copyStreamToCache(uri, displayName)
        return mapOf(
            "tempPath" to tempPath,
            "uri" to uri.toString(),
            "displayName" to displayName,
            "mimeType" to mimeType,
            "sizeBytes" to if (sizeBytes > 0) sizeBytes else File(tempPath).length(),
            "relativePath" to relativePath,
            "canDelete" to canDelete,
        )
    }

    private fun extractSafRelativePath(uri: Uri): String? {
        return runCatching {
            val docId = DocumentsContract.getDocumentId(uri)
            val colonIdx = docId.indexOf(':')
            if (colonIdx < 0) return null
            val rawPath = docId.substring(colonIdx + 1)
            val lastSlash = rawPath.lastIndexOf('/')
            if (lastSlash <= 0) null else "${rawPath.substring(0, lastSlash)}/"
        }.getOrNull()
    }

    private fun copyStreamToCache(
        uri: Uri,
        fileName: String?,
        prefix: String = "vault_import_",
    ): String {
        val safeName = (fileName ?: "file").replace(Regex("[^a-zA-Z0-9._-]"), "_")
        val destFile = File(activity.cacheDir, "$prefix${UUID.randomUUID()}_$safeName")
        try {
            activity.contentResolver.openInputStream(uri)?.use { input ->
                FileOutputStream(destFile).use { output ->
                    input.copyTo(output, bufferSize = 64 * 1024)
                    output.fd.sync()
                }
            } ?: throw IllegalStateException("Cannot open input stream for $uri")
            return destFile.absolutePath
        } catch (e: Exception) {
            runCatching { if (destFile.exists()) destFile.delete() }
            throw e
        }
    }

    private fun deleteSafDocuments(uris: List<String>, result: MethodChannel.Result) {
        executor.execute {
            var allDeleted = true
            for (raw in uris) {
                val ok = runCatching {
                    DocumentsContract.deleteDocument(activity.contentResolver, Uri.parse(raw))
                }.getOrDefault(false)
                if (!ok) allDeleted = false
            }
            postSuccess(result, if (allDeleted) "deleted" else "partial")
        }
    }

    private fun deleteNextLegacyUri() {
        val pending = pendingDeleteResult ?: return
        while (pendingLegacyDeleteIndex < pendingLegacyDeleteUris.size) {
            val uri = pendingLegacyDeleteUris[pendingLegacyDeleteIndex]
            try {
                activity.contentResolver.delete(uri, null, null)
                pendingLegacyDeleteIndex++
            } catch (e: SecurityException) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && e is RecoverableSecurityException) {
                    activity.startIntentSenderForResult(
                        e.userAction.actionIntent.intentSender,
                        REQ_DELETE_MEDIA,
                        null,
                        0,
                        0,
                        0,
                    )
                    return
                }
                pendingDeleteResult = null
                pending.success("userCancelled")
                return
            }
        }
        pendingDeleteResult = null
        pending.success("deleted")
    }

    private fun handleDeleteResult(resultCode: Int) {
        val pending = pendingDeleteResult ?: return
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            pendingDeleteResult = null
            pending.success(if (resultCode == Activity.RESULT_OK) "deleted" else "userCancelled")
            return
        }
        if (resultCode != Activity.RESULT_OK) {
            pendingDeleteResult = null
            pending.success("userCancelled")
            return
        }
        // Retry current item after RecoverableSecurityException grant on Android 10.
        val uri = pendingLegacyDeleteUris.getOrNull(pendingLegacyDeleteIndex)
        if (uri != null) {
            runCatching { activity.contentResolver.delete(uri, null, null) }
            pendingLegacyDeleteIndex++
        }
        deleteNextLegacyUri()
    }

    private fun restoreViaMediaStoreQ(
        tempPlainPath: String,
        displayName: String,
        mimeType: String,
        type: String,
        relativePath: String?,
        originalCreatedAt: Long?,
    ): String {
        val collection = when (type) {
            "video" -> MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            "image" -> MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            else -> {
                val rel = relativePath?.trim() ?: ""
                if (rel.startsWith("Documents", ignoreCase = true)) {
                    MediaStore.Files.getContentUri("external")
                } else {
                    MediaStore.Downloads.EXTERNAL_CONTENT_URI
                }
            }
        }
        val targetRel = resolveSafeRelativePath(type, relativePath)
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, displayName)
            put(MediaStore.MediaColumns.MIME_TYPE, mimeType)
            put(MediaStore.MediaColumns.RELATIVE_PATH, targetRel)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
            if (originalCreatedAt != null && originalCreatedAt > 0) {
                put(MediaStore.MediaColumns.DATE_TAKEN, originalCreatedAt)
            }
        }
        val resolver = activity.contentResolver
        val insertedUri = resolver.insert(collection, values)
            ?: throw IllegalStateException("MediaStore insert returned null for $displayName")
        try {
            resolver.openOutputStream(insertedUri)?.use { out ->
                FileInputStream(tempPlainPath).use { input ->
                    input.copyTo(out, bufferSize = 64 * 1024)
                    out.flush()
                }
            } ?: throw IllegalStateException("Cannot open MediaStore output stream")
            val done = ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }
            resolver.update(insertedUri, done, null, null)
            return "$targetRel$displayName"
        } catch (e: Exception) {
            runCatching { resolver.delete(insertedUri, null, null) }
            throw e
        }
    }

    private fun resolveSafeRelativePath(type: String, raw: String?): String {
        val cleaned = raw?.trim()?.trimStart('/')
        if (cleaned.isNullOrEmpty()) {
            return when (type) {
                "video" -> "${Environment.DIRECTORY_MOVIES}/Restored/"
                "image" -> "${Environment.DIRECTORY_PICTURES}/Restored/"
                else -> "${Environment.DIRECTORY_DOWNLOADS}/Restored/"
            }
        }
        val normalized = if (cleaned.endsWith("/")) cleaned else "$cleaned/"
        val validPrefix = when (type) {
            "video" -> normalized.startsWith("Movies/") || normalized.startsWith("DCIM/") || normalized.startsWith("Pictures/")
            "image" -> normalized.startsWith("Pictures/") || normalized.startsWith("DCIM/")
            else -> normalized.startsWith("Download/") || normalized.startsWith("Downloads/") || normalized.startsWith("Documents/")
        }
        return if (validPrefix) normalized else when (type) {
            "video" -> "${Environment.DIRECTORY_MOVIES}/Restored/"
            "image" -> "${Environment.DIRECTORY_PICTURES}/Restored/"
            else -> "${Environment.DIRECTORY_DOWNLOADS}/Restored/"
        }
    }

    @Suppress("DEPRECATION")
    private fun restoreLegacyFile(
        tempPlainPath: String,
        displayName: String,
        mimeType: String,
        type: String,
        relativePath: String?,
    ): String {
        val rootDir = when (type) {
            "video" -> Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES)
            "image" -> Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)
            else -> Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_DOWNLOADS)
        }
        val sub = relativePath?.trim('/')?.ifEmpty { "Restored" } ?: "Restored"
        val destDir = File(rootDir, sub).apply { if (!exists()) mkdirs() }
        val destFile = resolveUniqueFile(destDir, displayName)
        FileInputStream(tempPlainPath).use { input ->
            FileOutputStream(destFile).use { output ->
                input.copyTo(output, bufferSize = 64 * 1024)
                output.fd.sync()
            }
        }
        MediaScannerConnection.scanFile(activity, arrayOf(destFile.absolutePath), arrayOf(mimeType), null)
        return destFile.absolutePath
    }

    private fun resolveUniqueFile(dir: File, name: String): File {
        var candidate = File(dir, name)
        if (!candidate.exists()) return candidate
        val dot = name.lastIndexOf('.')
        val base = if (dot > 0) name.substring(0, dot) else name
        val ext = if (dot > 0) name.substring(dot) else ""
        var i = 1
        while (candidate.exists()) {
            candidate = File(dir, "${base}_$i$ext")
            i++
        }
        return candidate
    }

    private fun postSuccess(result: MethodChannel.Result, value: Any?) {
        mainHandler.post { result.success(value) }
    }

    private fun postError(result: MethodChannel.Result, code: String, message: String?) {
        mainHandler.post { result.error(code, message, null) }
    }

    private fun android.database.Cursor.getStringOrNull(col: String): String? {
        val idx = getColumnIndex(col)
        return if (idx >= 0 && !isNull(idx)) getString(idx) else null
    }

    private fun android.database.Cursor.getLongOrNull(col: String): Long? {
        val idx = getColumnIndex(col)
        return if (idx >= 0 && !isNull(idx)) getLong(idx) else null
    }
}
