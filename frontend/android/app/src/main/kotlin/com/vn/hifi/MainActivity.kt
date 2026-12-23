package com.vn.hifi

import android.content.ComponentName
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val securityChannel = "com.vn.hifi/security"
    private val iconChannel = "com.vn.hifi/icon"
    private val appUpdateChannel = "com.vn.hifi/app_update"
    private val mediaChannel = "com.vn.hifi/media"
    private val cryptoChannel = "com.vn.hifi/crypto"
    private var appUpdateHelper: InAppUpdateHelper? = null
    private var videoThumbnailHelper: VideoThumbnailHelper? = null
    private var galleryMediaHelper: GalleryMediaHelper? = null
    private var cryptoHelper: CryptoHelper? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Enable FLAG_SECURE by default to prevent screenshots and hide content in Recent Apps
       // window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, securityChannel)
            .setMethodCallHandler(::handleSecurityMethod)
        MethodChannel(messenger, iconChannel)
            .setMethodCallHandler(::handleIconMethod)
        val updateChannel = MethodChannel(messenger, appUpdateChannel)
        appUpdateHelper = InAppUpdateHelper(this, updateChannel)
        updateChannel.setMethodCallHandler(::handleAppUpdateMethod)
        videoThumbnailHelper = VideoThumbnailHelper()
        galleryMediaHelper = GalleryMediaHelper(this).apply {
            handleIncomingShareIntent(intent)
        }
        MethodChannel(messenger, mediaChannel)
            .setMethodCallHandler(::handleMediaMethod)
        cryptoHelper = CryptoHelper()
        MethodChannel(messenger, cryptoChannel)
            .setMethodCallHandler(::handleCryptoMethod)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        galleryMediaHelper?.handleIncomingShareIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        appUpdateHelper?.onResume()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (appUpdateHelper?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        if (galleryMediaHelper?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (galleryMediaHelper?.onRequestPermissionsResult(requestCode, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun onDestroy() {
        appUpdateHelper?.dispose()
        appUpdateHelper = null
        videoThumbnailHelper?.dispose()
        videoThumbnailHelper = null
        galleryMediaHelper?.dispose()
        galleryMediaHelper = null
        cryptoHelper?.dispose()
        cryptoHelper = null
        super.onDestroy()
    }

    private fun handleCryptoMethod(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "derivePbkdf2") {
            result.notImplemented()
            return
        }
        val helper = cryptoHelper
        val password = call.argument<String>("password")
        val salt = call.argument<ByteArray>("salt")
        val iterations = call.argument<Int>("iterations")
        val keyLength = call.argument<Int>("keyLength")
        if (helper == null || password == null || salt == null ||
            iterations == null || keyLength == null
        ) {
            result.error("INVALID_ARGS", "Missing or invalid PBKDF2 arguments.", null)
            return
        }
        helper.derivePbkdf2(password, salt, iterations, keyLength, result)
    }

    private fun handleMediaMethod(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "extractVideoThumbnail" -> {
                val helper = videoThumbnailHelper
                val path = call.argument<String>("path")
                if (helper == null || path.isNullOrBlank()) {
                    result.success(null)
                    return
                }
                val maxSize = call.argument<Int>("maxSize") ?: 480
                val quality = call.argument<Int>("quality") ?: 75
                helper.extractVideoThumbnail(path, maxSize, quality, result)
            }
            "requestMediaPermission" -> {
                val type = call.argument<String>("type") ?: "image"
                galleryMediaHelper?.requestMediaPermission(type, result)
                    ?: result.error("UNAVAILABLE", "Media helper unavailable.", null)
            }
            "listGalleryAlbums" -> {
                val type = call.argument<String>("type") ?: "image"
                galleryMediaHelper?.listGalleryAlbums(type, result)
                    ?: result.success(emptyList<Map<String, Any?>>())
            }
            "listGalleryMedia" -> {
                val type = call.argument<String>("type") ?: "image"
                val albumId = call.argument<String>("albumId")
                val limit = call.argument<Int>("limit") ?: 60
                val offset = call.argument<Int>("offset") ?: 0
                galleryMediaHelper?.listGalleryMedia(type, albumId, limit, offset, result)
                    ?: result.success(emptyList<Map<String, Any?>>())
            }
            "loadGalleryThumbnail" -> {
                val uri = call.argument<String>("uri") ?: ""
                val size = call.argument<Int>("size") ?: 256
                if (uri.isBlank()) {
                    result.success(null)
                } else {
                    galleryMediaHelper?.loadGalleryThumbnail(uri, size, result) ?: result.success(null)
                }
            }
            "copyUriToTemp" -> {
                val uri = call.argument<String>("uri") ?: ""
                val fileName = call.argument<String>("fileName")
                galleryMediaHelper?.copyUriToTemp(uri, fileName, result)
                    ?: result.error("UNAVAILABLE", "Media helper unavailable.", null)
            }
            "pickDocumentsWithSaf" -> {
                val allowMultiple = call.argument<Boolean>("allowMultiple") ?: true
                galleryMediaHelper?.pickDocumentsWithSaf(allowMultiple, result)
                    ?: result.success(emptyList<Map<String, Any?>>())
            }
            "deleteOriginalByUris" -> {
                val uris = call.argument<List<String>>("uris") ?: emptyList()
                val isDocument = call.argument<Boolean>("isDocument") ?: false
                galleryMediaHelper?.deleteOriginalByUris(uris, isDocument, result)
                    ?: result.success("failed")
            }
            "restoreMediaToGallery" -> {
                val tempPlainPath = call.argument<String>("tempPlainPath") ?: ""
                val displayName = call.argument<String>("displayName") ?: "restored_file"
                val mimeType = call.argument<String>("mimeType") ?: "application/octet-stream"
                val type = call.argument<String>("type") ?: "image"
                val relativePath = call.argument<String>("relativePath")
                val originalCreatedAt = call.argument<Number>("originalCreatedAt")?.toLong()
                galleryMediaHelper?.restoreMediaToGallery(
                    tempPlainPath,
                    displayName,
                    mimeType,
                    type,
                    relativePath,
                    originalCreatedAt,
                    result,
                ) ?: result.error("UNAVAILABLE", "Media helper unavailable.", null)
            }
            "renderPdfPageCount" -> {
                val path = call.argument<String>("path") ?: ""
                galleryMediaHelper?.renderPdfPageCount(path, result) ?: result.success(0)
            }
            "renderPdfPage" -> {
                val path = call.argument<String>("path") ?: ""
                val pageIndex = call.argument<Int>("pageIndex") ?: 0
                val targetWidth = call.argument<Int>("targetWidth") ?: 1080
                galleryMediaHelper?.renderPdfPage(path, pageIndex, targetWidth, result)
                    ?: result.success(null)
            }
            "consumePendingSharedFiles" -> {
                galleryMediaHelper?.consumePendingSharedFiles(result)
                    ?: result.success(emptyList<Map<String, Any?>>())
            }
            else -> result.notImplemented()
        }
    }

    private fun handleAppUpdateMethod(call: MethodCall, result: MethodChannel.Result) {
        val helper = appUpdateHelper
        if (helper == null) {
            result.error("UNAVAILABLE", "Update helper is not initialized.", null)
            return
        }
        when (call.method) {
            "checkForUpdate" -> helper.checkForUpdate(result)
            "startUpdate" -> helper.startUpdate(call.argument<Boolean>("immediate") ?: false, result)
            "completeUpdate" -> helper.completeUpdate(result)
            "getAppVersion" -> helper.getAppVersion(result)
            else -> result.notImplemented()
        }
    }

    private fun handleSecurityMethod(call: MethodCall, result: MethodChannel.Result) {
        if (call.method == "setSecureFlag") {
            val enabled = (call.arguments as? Boolean)
                ?: call.argument<Boolean>("enabled")
                ?: true
            if (enabled) {
                window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
            } else {
                window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
            }
            result.success(null)
        } else {
            result.notImplemented()
        }
    }

    private fun handleIconMethod(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "setAppIcon" -> {
                val iconId = call.argument<String>("iconId") ?: (call.arguments as? String)
                result.success(switchLauncherAlias(iconId))
            }
            "getAppIcon" -> result.success(currentLauncherAlias())
            else -> result.notImplemented()
        }
    }

    private fun switchLauncherAlias(iconId: String?): Boolean {
        if (iconId != "hifi" && iconId != "calculator") return false
        val hifiComponent = ComponentName(this, "$packageName.HifiAlias")
        val calcComponent = ComponentName(this, "$packageName.CalculatorAlias")
        val target = if (iconId == "calculator") calcComponent else hifiComponent
        val other = if (iconId == "calculator") hifiComponent else calcComponent
        // Enable target alias first so launcher always has an active entry point.
        setAliasEnabled(target, true)
        setAliasEnabled(other, false)
        return true
    }

    private fun setAliasEnabled(component: ComponentName, enabled: Boolean) {
        val state = if (enabled) {
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        } else {
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        }
        packageManager.setComponentEnabledSetting(
            component,
            state,
            PackageManager.DONT_KILL_APP,
        )
    }

    private fun currentLauncherAlias(): String {
        val calcComponent = ComponentName(this, "$packageName.CalculatorAlias")
        val state = packageManager.getComponentEnabledSetting(calcComponent)
        return if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
            "calculator"
        } else {
            "hifi"
        }
    }
}
