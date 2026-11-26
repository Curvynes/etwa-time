package ch.bbcag.bbc_student

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.work.Worker
import androidx.work.WorkerParameters
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.FlutterCallbackInformation
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference

class BackgroundRefreshWorker(
    appContext: Context,
    workerParams: WorkerParameters,
) : Worker(appContext, workerParams) {

    companion object {
        const val PREFS_NAME = "bbc_student_bg_refresh"
        const val KEY_LAST_TRIGGER_MS = "last_bg_refresh_trigger_ms"
        const val KEY_TRIGGER_COUNT = "bg_refresh_trigger_count"
        const val KEY_CALLBACK_HANDLE = "callback_handle"
        const val KEY_PERIODIC_INTERVAL_MINUTES = "periodic_interval_minutes"
        const val BG_CALLBACK_CHANNEL = "ch.bbcag.student/bg_callback"
        private const val DEFAULT_ENTRYPOINT = "backgroundRefreshEntrypoint"
        private const val WORKER_TIMEOUT_SECONDS = 45L
    }

    override fun doWork(): Result {
        val mainHandler = Handler(Looper.getMainLooper())
        val engineRef = AtomicReference<FlutterEngine?>(null)
        @Suppress("UNUSED_VARIABLE")
        var systemBridgeRef: NativeSystemBridge? = null

        return try {
            val prefs = applicationContext.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val count = prefs.getLong(KEY_TRIGGER_COUNT, 0L)
            val callbackHandle = prefs.getLong(KEY_CALLBACK_HANDLE, 0L)
            prefs.edit()
                .putLong(KEY_LAST_TRIGGER_MS, System.currentTimeMillis())
                .putLong(KEY_TRIGGER_COUNT, count + 1L)
                .apply()

            val completionLatch = CountDownLatch(1)

            val posted = mainHandler.post {
                try {
                    val flutterLoader = FlutterInjector.instance().flutterLoader()
                    flutterLoader.startInitialization(applicationContext)
                    flutterLoader.ensureInitializationComplete(applicationContext, null)

                    // FlutterEngine(applicationContext) automatically registers plugins via GeneratedPluginRegistrant.
                    val engine = FlutterEngine(applicationContext)
                    engineRef.set(engine)

                    val messenger = engine.dartExecutor.binaryMessenger
                    systemBridgeRef = NativeSystemBridge(applicationContext, messenger)
                    IsolatedWebViewFactory.registerAdminChannel(messenger)

                    MethodChannel(messenger, BG_CALLBACK_CHANNEL).setMethodCallHandler { call, result ->
                        when (call.method) {
                            "backgroundRefreshComplete" -> {
                                result.success(true)
                                completionLatch.countDown()
                            }
                            else -> result.notImplemented()
                        }
                    }

                    val appBundlePath = flutterLoader.findAppBundlePath()
                    val callbackInfo = if (callbackHandle > 0L) {
                        FlutterCallbackInformation.lookupCallbackInformation(callbackHandle)
                    } else {
                        null
                    }

                    if (callbackInfo != null) {
                        engine.dartExecutor.executeDartCallback(
                            DartExecutor.DartCallback(
                                applicationContext.assets,
                                appBundlePath,
                                callbackInfo,
                            ),
                        )
                    } else {
                        engine.dartExecutor.executeDartEntrypoint(
                            DartExecutor.DartEntrypoint(appBundlePath, DEFAULT_ENTRYPOINT),
                        )
                    }
                } catch (_: Throwable) {
                    completionLatch.countDown()
                }
            }

            if (posted) {
                try {
                    completionLatch.await(WORKER_TIMEOUT_SECONDS, TimeUnit.SECONDS)
                } catch (_: InterruptedException) {
                    Thread.currentThread().interrupt()
                }
            }

            Result.success()
        } catch (_: Throwable) {
            Result.success()
        } finally {
            val cleanupLatch = CountDownLatch(1)
            val cleanupPosted = mainHandler.post {
                try {
                    systemBridgeRef = null
                    engineRef.getAndSet(null)?.destroy()
                } catch (_: Throwable) {
                } finally {
                    cleanupLatch.countDown()
                }
            }
            if (cleanupPosted) {
                try {
                    cleanupLatch.await(5L, TimeUnit.SECONDS)
                } catch (_: InterruptedException) {
                    Thread.currentThread().interrupt()
                }
            }
        }
    }
}
