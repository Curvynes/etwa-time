package ch.bbcag.bbc_student

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterFragmentActivity() {

    private var calendarBridge: NativeCalendarBridge? = null
    private var systemBridge: NativeSystemBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        calendarBridge = NativeCalendarBridge(this, messenger)
        systemBridge = NativeSystemBridge(applicationContext, messenger)

        IsolatedWebViewFactory.registerAdminChannel(messenger)
        flutterEngine.platformViewsController.registry.registerViewFactory(
            IsolatedWebViewFactory.VIEW_TYPE,
            IsolatedWebViewFactory(messenger),
        )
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
