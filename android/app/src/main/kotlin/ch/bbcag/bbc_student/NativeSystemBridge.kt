package ch.bbcag.bbc_student

import android.content.ActivityNotFoundException
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.PowerManager
import android.provider.MediaStore
import android.provider.Settings
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import androidx.work.Constraints
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Locale
import java.util.concurrent.TimeUnit

class NativeSystemBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "ch.bbcag.student/system"
        private const val REFRESH_WORK_NAME = "ch.bbcag.student.refresh"
        private const val PERIODIC_REFRESH_WORK_NAME = "ch.bbcag.student.periodic_refresh"
    }

    private val channel = MethodChannel(messenger, CHANNEL_NAME)

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isLowPowerMode" -> result.success(isLowPowerMode())
            "scheduleBackgroundRefresh" -> {
                val earliestDelayMinutes = call.argument<Number>("earliestDelayMinutes")?.toInt() ?: 15
                val periodicIntervalMinutes = call.argument<Number>("periodicIntervalMinutes")?.toInt()
                val callbackHandle = call.argument<Number>("callbackHandle")?.toLong()
                result.success(
                    scheduleBackgroundRefresh(
                        earliestDelayMinutes = earliestDelayMinutes,
                        periodicIntervalMinutes = periodicIntervalMinutes,
                        callbackHandle = callbackHandle,
                    ),
                )
            }
            "cancelBackgroundRefresh" -> result.success(cancelBackgroundRefresh())
            "openFile" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "path is required", null)
                    return
                }
                val mimeType = call.argument<String>("mimeType")
                result.success(openFile(path, mimeType))
            }
            "saveJsonExport" -> {
                val fileName = call.argument<String>("fileName")
                val content = call.argument<String>("content")
                if (fileName.isNullOrBlank() || content == null) {
                    result.error("INVALID_ARGS", "fileName and content are required", null)
                    return
                }
                result.success(saveJsonExport(fileName, content))
            }
            "canInstallPackages" -> result.success(canInstallPackages())
            "openInstallUnknownAppsSettings" -> result.success(openInstallUnknownAppsSettings())
            "installApk" -> {
                val path = call.argument<String>("path")
                if (path.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "path is required", null)
                    return
                }
                result.success(installApk(path))
            }
            "updateHomeWidgets" -> {
                val snapshotJson = call.argument<String>("snapshotJson")
                if (snapshotJson == null) {
                    result.error("INVALID_ARGS", "snapshotJson is required", null)
                    return
                }
                result.success(EtwaWidgetStore.saveAndRefresh(context, snapshotJson))
            }
            else -> result.notImplemented()
        }
    }

    private fun isLowPowerMode(): Boolean {
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        return powerManager?.isPowerSaveMode ?: false
    }

    private fun scheduleBackgroundRefresh(
        earliestDelayMinutes: Int,
        periodicIntervalMinutes: Int?,
        callbackHandle: Long?,
    ): Boolean {
        return try {
            val prefs = context.getSharedPreferences(
                BackgroundRefreshWorker.PREFS_NAME,
                Context.MODE_PRIVATE,
            )
            val editor = prefs.edit()
            if (callbackHandle != null && callbackHandle > 0L) {
                editor.putLong(BackgroundRefreshWorker.KEY_CALLBACK_HANDLE, callbackHandle)
            }
            if (periodicIntervalMinutes != null && periodicIntervalMinutes > 0) {
                editor.putInt(
                    BackgroundRefreshWorker.KEY_PERIODIC_INTERVAL_MINUTES,
                    periodicIntervalMinutes,
                )
            }
            editor.apply()

            val persistedInterval = prefs.getInt(
                BackgroundRefreshWorker.KEY_PERIODIC_INTERVAL_MINUTES,
                0,
            )
            val intervalMinutes = (
                periodicIntervalMinutes
                    ?: persistedInterval.takeIf { it > 0 }
                    ?: earliestDelayMinutes
                ).coerceAtLeast(15)
            val earliestMinutes = earliestDelayMinutes.coerceAtLeast(1)

            val constraints = Constraints.Builder()
                .setRequiredNetworkType(NetworkType.CONNECTED)
                .build()

            val workManager = WorkManager.getInstance(context)

            val periodicInitialDelay = if (earliestMinutes < intervalMinutes) {
                val oneShotRequest = OneTimeWorkRequestBuilder<BackgroundRefreshWorker>()
                    .setConstraints(constraints)
                    .setInitialDelay(earliestMinutes.toLong(), TimeUnit.MINUTES)
                    .build()
                workManager.enqueueUniqueWork(
                    REFRESH_WORK_NAME,
                    ExistingWorkPolicy.REPLACE,
                    oneShotRequest,
                )
                intervalMinutes.toLong()
            } else {
                workManager.cancelUniqueWork(REFRESH_WORK_NAME)
                earliestMinutes.toLong()
            }

            val periodicRequest = PeriodicWorkRequestBuilder<BackgroundRefreshWorker>(
                intervalMinutes.toLong(),
                TimeUnit.MINUTES,
            )
                .setConstraints(constraints)
                .setInitialDelay(periodicInitialDelay, TimeUnit.MINUTES)
                .build()

            workManager.enqueueUniquePeriodicWork(
                PERIODIC_REFRESH_WORK_NAME,
                ExistingPeriodicWorkPolicy.UPDATE,
                periodicRequest,
            )
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun cancelBackgroundRefresh(): Boolean {
        return try {
            val workManager = WorkManager.getInstance(context)
            workManager.cancelUniqueWork(REFRESH_WORK_NAME)
            workManager.cancelUniqueWork(PERIODIC_REFRESH_WORK_NAME)
            true
        } catch (_: Throwable) {
            false
        }
    }

    private fun openFile(path: String, mimeType: String?): Boolean {
        val file = File(path)
        if (!file.exists()) return false
        return try {
            val authority = "${context.packageName}.fileprovider"
            val uri = FileProvider.getUriForFile(context, authority, file)
            val resolvedMime = mimeType?.takeIf { it.isNotBlank() }
                ?: MimeTypeMap.getSingleton()
                    .getMimeTypeFromExtension(file.extension.lowercase(Locale.ROOT))
                ?: "*/*"
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, resolvedMime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        } catch (_: Throwable) {
            false
        }
    }

    private fun saveJsonExport(fileName: String, content: String): String? {
        val safeFileName = File(fileName).name.ifBlank { "bbcstudent-export.json" }
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                val resolver = context.contentResolver
                val values = ContentValues().apply {
                    put(MediaStore.MediaColumns.DISPLAY_NAME, safeFileName)
                    put(MediaStore.MediaColumns.MIME_TYPE, "application/json")
                    put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
                }
                val uri = resolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values)
                    ?: return null
                val outputStream = resolver.openOutputStream(uri)
                if (outputStream == null) {
                    resolver.delete(uri, null, null)
                    return null
                }
                outputStream.use { stream ->
                    stream.write(content.toByteArray(Charsets.UTF_8))
                }
                "Downloads/$safeFileName"
            } else {
                val dir = context.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                    ?: context.filesDir
                if (!dir.exists()) {
                    dir.mkdirs()
                }
                val file = File(dir, safeFileName)
                file.writeText(content, Charsets.UTF_8)
                file.absolutePath
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun canInstallPackages(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.packageManager.canRequestPackageInstalls()
            } else {
                true
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun openInstallUnknownAppsSettings(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${context.packageName}"),
                ).apply {
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                context.startActivity(intent)
                true
            } else {
                true
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun installApk(path: String): String {
        val file = File(path)
        if (!file.exists()) return "failed"
        if (!canInstallPackages()) {
            openInstallUnknownAppsSettings()
            return "needs_permission"
        }
        return try {
            val authority = "${context.packageName}.fileprovider"
            val uri = FileProvider.getUriForFile(context, authority, file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(intent)
            "launched"
        } catch (_: Throwable) {
            "failed"
        }
    }
}
