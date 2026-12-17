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
        MethodChannel(messenger, mediaChannel)
            .setMethodCallHandler(::handleMediaMethod)
        cryptoHelper = CryptoHelper()
        MethodChannel(messenger, cryptoChannel)
            .setMethodCallHandler(::handleCryptoMethod)
    }

    override fun onResume() {
        super.onResume()
        appUpdateHelper?.onResume()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (appUpdateHelper?.onActivityResult(requestCode, resultCode, data) == true) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onDestroy() {
        appUpdateHelper?.dispose()
        appUpdateHelper = null
        videoThumbnailHelper?.dispose()
        videoThumbnailHelper = null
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
        if (call.method != "extractVideoThumbnail") {
            result.notImplemented()
            return
        }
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
        if (iconId != "calculator" && iconId != "notes") return false
        val calcComponent = ComponentName(this, "$packageName.CalculatorAlias")
        val notesComponent = ComponentName(this, "$packageName.NotesAlias")
        val enableNotes = iconId == "notes"
        setAliasEnabled(if (enableNotes) notesComponent else calcComponent, true)
        setAliasEnabled(if (enableNotes) calcComponent else notesComponent, false)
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
        val notesComponent = ComponentName(this, "$packageName.NotesAlias")
        val state = packageManager.getComponentEnabledSetting(notesComponent)
        return if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
            "notes"
        } else {
            "calculator"
        }
    }
}
