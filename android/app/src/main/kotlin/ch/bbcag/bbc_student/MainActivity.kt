package ch.bbcag.bbc_student

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val DEEP_LINK_CHANNEL = "ch.bbcag.student/deep_links"
        private const val DEEP_LINK_SCHEME = "bbcstudent"
    }

    private var calendarBridge: NativeCalendarBridge? = null
    private var systemBridge: NativeSystemBridge? = null
    private var deepLinkChannel: MethodChannel? = null
    private var initialDeepLink: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        calendarBridge = NativeCalendarBridge(this, messenger)
        systemBridge = NativeSystemBridge(applicationContext, messenger)

        if (initialDeepLink == null) {
            initialDeepLink = extractDeepLink(intent)
            if (initialDeepLink != null) {
                intent?.data = null
            }
        }

        deepLinkChannel = MethodChannel(messenger, DEEP_LINK_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialLink" -> {
                        val link = initialDeepLink ?: extractDeepLink(intent)
                        initialDeepLink = null
                        if (link != null) {
                            intent?.data = null
                        }
                        result.success(link)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        IsolatedWebViewFactory.registerAdminChannel(messenger)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            IsolatedWebViewFactory.VIEW_TYPE,
            IsolatedWebViewFactory(messenger),
        )
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = extractDeepLink(intent) ?: return
        intent.data = null
        val channel = deepLinkChannel
        if (channel != null) {
            channel.invokeMethod("onLink", link)
        } else {
            initialDeepLink = link
        }
    }

    private fun extractDeepLink(intent: Intent?): String? {
        val data = intent?.data ?: return null
        val scheme = data.scheme?.lowercase(Locale.ROOT) ?: return null
        if (scheme != DEEP_LINK_SCHEME) return null
        return intent.dataString ?: data.toString()
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        if (calendarBridge?.onRequestPermissionsResult(requestCode, permissions, grantResults) == true) {
            return
        }
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }
}
