package com.vn.hifi

import android.app.Activity
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import com.google.android.play.core.appupdate.AppUpdateInfo
import com.google.android.play.core.appupdate.AppUpdateManager
import com.google.android.play.core.appupdate.AppUpdateManagerFactory
import com.google.android.play.core.appupdate.AppUpdateOptions
import com.google.android.play.core.install.InstallStateUpdatedListener
import com.google.android.play.core.install.model.AppUpdateType
import com.google.android.play.core.install.model.InstallStatus
import com.google.android.play.core.install.model.UpdateAvailability
import io.flutter.plugin.common.MethodChannel

/**
 * Bridges Google Play In-App Update APIs to a Flutter [MethodChannel].
 */
class InAppUpdateHelper(
    private val activity: Activity,
    private val channel: MethodChannel,
) {
    private val appUpdateManager: AppUpdateManager =
        AppUpdateManagerFactory.create(activity)
    private var pendingUpdateResult: MethodChannel.Result? = null
    private var isListenerRegistered = false

    private val installStateListener = InstallStateUpdatedListener { state ->
        when (state.installStatus()) {
            InstallStatus.DOWNLOADED -> {
                channel.invokeMethod("onUpdateDownloaded", null)
                unregisterInstallListener()
            }
            InstallStatus.INSTALLED,
            InstallStatus.CANCELED,
            InstallStatus.FAILED -> unregisterInstallListener()
            else -> Unit
        }
    }

    /** Checks Google Play for an available app update and returns metadata. */
    fun checkForUpdate(result: MethodChannel.Result) {
        appUpdateManager.appUpdateInfo
            .addOnSuccessListener { info -> result.success(buildUpdateInfoMap(info)) }
            .addOnFailureListener { error -> result.success(buildUnavailableMap(error)) }
    }

    /** Starts either an immediate or flexible in-app update flow. */
    fun startUpdate(immediate: Boolean, result: MethodChannel.Result) {
        if (pendingUpdateResult != null) {
            result.error("UPDATE_IN_PROGRESS", "An update flow is already active.", null)
            return
        }
        pendingUpdateResult = result
        val updateType = if (immediate) AppUpdateType.IMMEDIATE else AppUpdateType.FLEXIBLE
        appUpdateManager.appUpdateInfo
            .addOnSuccessListener { info -> launchUpdateFlow(info, updateType) }
            .addOnFailureListener { finishPendingUpdate(false) }
    }

    /** Triggers installation of a downloaded flexible update. */
    fun completeUpdate(result: MethodChannel.Result) {
        appUpdateManager.completeUpdate()
            .addOnSuccessListener { result.success(true) }
            .addOnFailureListener { result.success(false) }
    }

    /** Returns the current app version name and version code from PackageManager. */
    fun getAppVersion(result: MethodChannel.Result) {
        try {
            val info = readPackageInfo()
            val code = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                info.longVersionCode
            } else {
                @Suppress("DEPRECATION")
                info.versionCode.toLong()
            }
            result.success(
                mapOf(
                    "versionName" to (info.versionName ?: "1.0.0"),
                    "versionCode" to code,
                ),
            )
        } catch (e: Exception) {
            result.success(mapOf("versionName" to "1.0.0", "versionCode" to 1L))
        }
    }

    /** Resumes stalled immediate updates or notifies when a flexible update is ready. */
    fun onResume() {
        appUpdateManager.appUpdateInfo.addOnSuccessListener { info ->
            if (info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS) {
                val options = AppUpdateOptions.newBuilder(AppUpdateType.IMMEDIATE).build()
                try {
                    appUpdateManager.startUpdateFlowForResult(
                        info,
                        activity,
                        options,
                        UPDATE_REQUEST_CODE,
                    )
                } catch (_: Exception) {
                    // Ignore stale IntentSender errors when resuming an interrupted update.
                }
            } else if (info.installStatus() == InstallStatus.DOWNLOADED) {
                channel.invokeMethod("onUpdateDownloaded", null)
            }
        }
    }

    /** Handles the result from the Google Play update activity. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != UPDATE_REQUEST_CODE) return false
        val accepted = resultCode == Activity.RESULT_OK
        if (!accepted) {
            unregisterInstallListener()
        }
        finishPendingUpdate(accepted)
        return true
    }

    /** Releases native listeners and clears pending callbacks. */
    fun dispose() {
        unregisterInstallListener()
        pendingUpdateResult = null
    }

    private fun finishPendingUpdate(success: Boolean) {
        val pending = pendingUpdateResult
        pendingUpdateResult = null
        pending?.success(success)
    }

    private fun launchUpdateFlow(
        info: AppUpdateInfo,
        updateType: Int,
    ) {
        if (pendingUpdateResult == null || !info.isUpdateTypeAllowed(updateType)) {
            finishPendingUpdate(false)
            return
        }
        if (updateType == AppUpdateType.FLEXIBLE) {
            registerInstallListener()
        }
        val options = AppUpdateOptions.newBuilder(updateType).build()
        val started = try {
            appUpdateManager.startUpdateFlowForResult(
                info,
                activity,
                options,
                UPDATE_REQUEST_CODE,
            )
        } catch (_: Exception) {
            false
        }
        if (!started) {
            unregisterInstallListener()
            finishPendingUpdate(false)
        }
    }

    private fun buildUpdateInfoMap(info: AppUpdateInfo): Map<String, Any?> {
        val isAvailable = info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
        return mapOf(
            "available" to isAvailable,
            "immediateAllowed" to info.isUpdateTypeAllowed(AppUpdateType.IMMEDIATE),
            "flexibleAllowed" to info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE),
            "updatePriority" to info.updatePriority(),
            "stalenessDays" to info.clientVersionStalenessDays(),
            "installStatus" to info.installStatus(),
            "availableVersionCode" to info.availableVersionCode(),
        )
    }

    private fun buildUnavailableMap(error: Exception): Map<String, Any?> {
        return mapOf(
            "available" to false,
            "immediateAllowed" to false,
            "flexibleAllowed" to false,
            "updatePriority" to 0,
            "stalenessDays" to null,
            "installStatus" to InstallStatus.UNKNOWN,
            "availableVersionCode" to 0,
            "errorCode" to (error.message ?: "PLAY_STORE_UNAVAILABLE"),
        )
    }

    private fun registerInstallListener() {
        if (isListenerRegistered) return
        appUpdateManager.registerListener(installStateListener)
        isListenerRegistered = true
    }

    private fun unregisterInstallListener() {
        if (!isListenerRegistered) return
        appUpdateManager.unregisterListener(installStateListener)
        isListenerRegistered = false
    }

    private fun readPackageInfo(): PackageInfo {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            activity.packageManager.getPackageInfo(
                activity.packageName,
                PackageManager.PackageInfoFlags.of(0),
            )
        } else {
            @Suppress("DEPRECATION")
            activity.packageManager.getPackageInfo(activity.packageName, 0)
        }
    }

    companion object {
        private const val UPDATE_REQUEST_CODE = 7102
    }
}
