package ch.bbcag.bbc_student

import android.annotation.SuppressLint
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.View
import android.webkit.CookieManager
import android.webkit.JavascriptInterface
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebSettings
import android.webkit.WebStorage
import android.webkit.WebView
import android.webkit.WebViewClient
import androidx.webkit.ProfileStore
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicInteger

class IsolatedWebViewFactory(
    private val messenger: BinaryMessenger,
) : PlatformViewFactory(StandardMessageCodec.INSTANCE) {

    companion object {
        const val VIEW_TYPE = "ch.bbcag.student/isolated_webview"
        const val ADMIN_CHANNEL = "ch.bbcag.student/isolated_webview_admin"

        fun registerAdminChannel(messenger: BinaryMessenger) {
            MethodChannel(messenger, ADMIN_CHANNEL).setMethodCallHandler { call, result ->
                when (call.method) {
                    "clearProfileData" -> {
                        val profileName = call.argument<String>("profileName")
                        @Suppress("UNCHECKED_CAST")
                        val domains = (call.argument<List<*>>("domains"))?.map { it.toString() }
                        clearProfileData(profileName, domains, result)
                    }
                    "getCookies" -> {
                        val profileName = call.argument<String>("profileName")
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.error("INVALID_ARGS", "url is required", null)
                            return@setMethodCallHandler
                        }
                        getCookies(profileName, url, result)
                    }
                    else -> result.notImplemented()
                }
            }
        }

        private fun getCookies(
            profileName: String?,
            url: String,
            result: MethodChannel.Result,
        ) {
            try {
                val cookieManager: CookieManager? = if (!profileName.isNullOrBlank() &&
                    WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
                ) {
                    ProfileStore.getInstance().getProfile(profileName)?.cookieManager
                } else {
                    CookieManager.getInstance()
                }
                result.success(cookieManager?.getCookie(url))
            } catch (t: Throwable) {
                result.error("GET_COOKIES_FAILED", t.message, null)
            }
        }

        private fun clearProfileData(
            profileName: String?,
            @Suppress("UNUSED_PARAMETER") domains: List<String>?,
            result: MethodChannel.Result,
        ) {
            var cleared = false
            try {
                if (!profileName.isNullOrBlank() &&
                    WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
                ) {
                    val store = ProfileStore.getInstance()
                    val profile = store.getProfile(profileName)
                    if (profile != null) {
                        profile.cookieManager.removeAllCookies { _ ->
                            profile.cookieManager.flush()
                        }
                        profile.webStorage.deleteAllData()
                        cleared = true
                    }
                    try {
                        store.deleteProfile(profileName)
                        cleared = true
                    } catch (_: IllegalStateException) {
                        // Profile still attached to an active WebView; storage/cookies cleared above.
                    }
                }
                if (!cleared) {
                    val cookieManager = CookieManager.getInstance()
                    cookieManager.removeAllCookies { _ ->
                        cookieManager.flush()
                    }
                    WebStorage.getInstance().deleteAllData()
                }
                result.success(true)
            } catch (t: Throwable) {
                result.error("CLEAR_FAILED", t.message, null)
            }
        }
    }

    override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
        val params = (args as? Map<*, *>)
            ?.entries
            ?.mapNotNull { (k, v) -> k?.toString()?.let { it to v } }
            ?.toMap()
            ?: emptyMap()
        return IsolatedWebView(context, messenger, viewId, params)
    }
}

private class IsolatedWebView(
    private val context: Context,
    messenger: BinaryMessenger,
    viewId: Int,
    creationParams: Map<String, Any?>,
) : PlatformView, MethodChannel.MethodCallHandler {

    private val mainHandler = Handler(Looper.getMainLooper())
    private val channel = MethodChannel(messenger, "${IsolatedWebViewFactory.VIEW_TYPE}_$viewId")
    private val webView = WebView(context)
    private var activeCookieManager: CookieManager = CookieManager.getInstance()
    private val asyncCounter = AtomicInteger(1)
    private val pendingAsyncCalls = ConcurrentHashMap<Int, MethodChannel.Result>()

    private val interceptSchemes: Set<String> = (creationParams["interceptSchemes"] as? List<*>)
        ?.mapNotNull { it?.toString()?.lowercase(Locale.ROOT) }
        ?.toSet()
        ?: emptySet()

    private val interceptHost: String? = (creationParams["interceptHost"] as? String)
        ?.takeIf { it.isNotBlank() }
        ?.lowercase(Locale.ROOT)

    private val interceptPathPrefix: String? = (creationParams["interceptPathPrefix"] as? String)
        ?.takeIf { it.isNotBlank() }

    init {
        configureWebView(creationParams)
        channel.setMethodCallHandler(this)

        val initialUrl = creationParams["initialUrl"] as? String
        if (!initialUrl.isNullOrBlank()) {
            webView.loadUrl(initialUrl)
        }
    }

    @SuppressLint("SetJavaScriptEnabled")
    private fun configureWebView(creationParams: Map<String, Any?>) {
        val profileName = creationParams["profileName"] as? String
        var cookieManager = CookieManager.getInstance()

        if (!profileName.isNullOrBlank() &&
            WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)
        ) {
            try {
                WebViewCompat.setProfile(webView, profileName)
                val profile = ProfileStore.getInstance().getProfile(profileName)
                if (profile != null) {
                    cookieManager = profile.cookieManager
                }
            } catch (_: Throwable) {
                // Fallback to default WebView profile if multi-profile attachment fails.
            }
        }

        webView.settings.apply {
            javaScriptEnabled = true
            domStorageEnabled = true
            mixedContentMode = WebSettings.MIXED_CONTENT_NEVER_ALLOW
            javaScriptCanOpenWindowsAutomatically = false
            setSupportMultipleWindows(false)
            val customUserAgent = creationParams["userAgent"] as? String
            if (!customUserAgent.isNullOrBlank()) {
                userAgentString = customUserAgent
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            webView.importantForAutofill = View.IMPORTANT_FOR_AUTOFILL_YES
        }

        activeCookieManager = cookieManager
        cookieManager.setAcceptCookie(true)
        cookieManager.setAcceptThirdPartyCookies(webView, true)

        webView.addJavascriptInterface(AsyncJsBridge(), "__bbcAsyncBridge")

        webView.webViewClient = object : WebViewClient() {
            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                super.onPageStarted(view, url, favicon)
                if (url != null) {
                    channel.invokeMethod("onPageStarted", mapOf("url" to url))
                }
            }

            override fun onPageFinished(view: WebView?, url: String?) {
                super.onPageFinished(view, url)
                try {
                    activeCookieManager.flush()
                } catch (_: Throwable) {
                }
                if (url != null) {
                    channel.invokeMethod("onPageFinished", mapOf("url" to url))
                }
            }

            override fun onReceivedError(
                view: WebView?,
                request: WebResourceRequest?,
                error: WebResourceError?,
            ) {
                super.onReceivedError(view, request, error)
                if (request?.isForMainFrame == true) {
                    channel.invokeMethod(
                        "onWebResourceError",
                        mapOf(
                            "url" to request.url?.toString(),
                            "errorCode" to (error?.errorCode ?: -1),
                            "description" to (error?.description?.toString() ?: "Unknown error"),
                        ),
                    )
                }
            }

            override fun shouldOverrideUrlLoading(
                view: WebView?,
                request: WebResourceRequest?,
            ): Boolean {
                val uri = request?.url ?: return false
                val url = uri.toString()
                val scheme = uri.scheme?.lowercase(Locale.ROOT) ?: ""
                val host = uri.host?.lowercase(Locale.ROOT) ?: ""
                val path = uri.path ?: ""
                val method = request.method?.uppercase(Locale.ROOT) ?: "GET"
                val isMainFrame = request.isForMainFrame

                val matchesScheme = scheme in interceptSchemes
                val matchesHost = method == "GET" &&
                    interceptHost != null &&
                    host == interceptHost &&
                    (interceptPathPrefix == null || path.startsWith(interceptPathPrefix))

                if (matchesScheme || matchesHost) {
                    channel.invokeMethod(
                        "onInterceptedUrl",
                        mapOf(
                            "url" to url,
                            "scheme" to scheme,
                            "isMainFrame" to isMainFrame,
                        ),
                    )
                    return true
                }

                // Forward external app schemes (e.g. Microsoft Authenticator / Passkey / intent://)
                // to Android instead of failing with ERR_UNKNOWN_URL_SCHEME inside WebView.
                if (scheme !in setOf("http", "https", "about", "javascript", "data", "blob")) {
                    if (scheme == "intent") {
                        try {
                            val intent = Intent.parseUri(url, Intent.URI_INTENT_SCHEME).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            try {
                                context.startActivity(intent)
                                return true
                            } catch (_: ActivityNotFoundException) {
                                val fallbackUrl = intent.getStringExtra("browser_fallback_url")
                                if (!fallbackUrl.isNullOrBlank()) {
                                    view?.loadUrl(fallbackUrl)
                                }
                                return true
                            }
                        } catch (_: Throwable) {
                            return true
                        }
                    }
                    try {
                        val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        context.startActivity(intent)
                    } catch (_: Throwable) {
                    }
                    return true
                }

                channel.invokeMethod(
                    "onNavigationRequest",
                    mapOf(
                        "url" to url,
                        "isMainFrame" to isMainFrame,
                    ),
                )
                return false
            }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "loadUrl" -> {
                val url = call.argument<String>("url")
                if (url.isNullOrBlank()) {
                    result.error("INVALID_ARGS", "url is required", null)
                    return
                }
                val rawHeaders = call.argument<Map<*, *>>("headers")
                if (rawHeaders != null && rawHeaders.isNotEmpty()) {
                    val headers = rawHeaders.entries
                        .mapNotNull { (k, v) -> if (k != null && v != null) k.toString() to v.toString() else null }
                        .toMap()
                    webView.loadUrl(url, headers)
                } else {
                    webView.loadUrl(url)
                }
                result.success(true)
            }
            "evaluateJavascript" -> {
                val script = call.argument<String>("script")
                if (script == null) {
                    result.error("INVALID_ARGS", "script is required", null)
                    return
                }
                webView.evaluateJavascript(script) { value ->
                    result.success(value)
                }
            }
            "callAsyncJavaScript" -> {
                val functionBody = call.argument<String>("functionBody")
                if (functionBody == null) {
                    result.error("INVALID_ARGS", "functionBody is required", null)
                    return
                }
                val arguments = call.argument<Map<*, *>>("arguments")
                executeAsyncJavaScript(functionBody, arguments, result)
            }
            "reload" -> {
                webView.reload()
                result.success(true)
            }
            "goBack" -> {
                if (webView.canGoBack()) {
                    webView.goBack()
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "canGoBack" -> result.success(webView.canGoBack())
            "goForward" -> {
                if (webView.canGoForward()) {
                    webView.goForward()
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "canGoForward" -> result.success(webView.canGoForward())
            "getCurrentUrl" -> result.success(webView.url)
            else -> result.notImplemented()
        }
    }

    private fun executeAsyncJavaScript(
        functionBody: String,
        arguments: Map<*, *>?,
        result: MethodChannel.Result,
    ) {
        val callId = asyncCounter.getAndIncrement()
        pendingAsyncCalls[callId] = result

        val validIdentifier = Regex("^[A-Za-z_\\$][A-Za-z0-9_\\$]*$")
        val entries = arguments
            ?.entries
            ?.mapNotNull { (k, v) ->
                val name = k?.toString()
                if (name != null && validIdentifier.matches(name)) name to v else null
            }
            ?: emptyList()

        val paramList = entries.joinToString(", ") { it.first }
        val argValuesArray = JSONArray(entries.map { JSONObject.wrap(it.second) })

        val script = """
            (async function() {
              try {
                const __fn = async function($paramList) {
            $functionBody
                };
                const __vals = ${argValuesArray.toString()};
                const __res = await __fn(...__vals);
                window.__bbcAsyncBridge.onResult($callId, JSON.stringify({ ok: true, value: __res === undefined ? null : __res }));
              } catch (e) {
                window.__bbcAsyncBridge.onResult($callId, JSON.stringify({ ok: false, error: String(e && e.message ? e.message : e) }));
              }
            })();
        """.trimIndent()

        webView.evaluateJavascript(script, null)
    }

    private inner class AsyncJsBridge {
        @JavascriptInterface
        fun onResult(callId: Int, payload: String) {
            val pending = pendingAsyncCalls.remove(callId) ?: return
            mainHandler.post {
                try {
                    val json = JSONObject(payload)
                    if (json.optBoolean("ok", false)) {
                        val value = if (json.isNull("value")) null else jsonToKotlin(json.get("value"))
                        pending.success(value)
                    } else {
                        val err = json.optString("error", "JavaScript execution failed")
                        pending.error("JS_ERROR", err, null)
                    }
                } catch (t: Throwable) {
                    pending.error("JS_PARSE_ERROR", t.message, null)
                }
            }
        }
    }

    private fun jsonToKotlin(value: Any?): Any? {
        return when (value) {
            null, JSONObject.NULL -> null
            is JSONObject -> {
                val map = LinkedHashMap<String, Any?>()
                val keys = value.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    map[key] = jsonToKotlin(value.get(key))
                }
                map
            }
            is JSONArray -> {
                val list = ArrayList<Any?>(value.length())
                for (i in 0 until value.length()) {
                    list.add(jsonToKotlin(value.get(i)))
                }
                list
            }
            else -> value
        }
    }

    override fun getView(): View = webView

    override fun dispose() {
        try {
            activeCookieManager.flush()
        } catch (_: Throwable) {
        }
        channel.setMethodCallHandler(null)
        pendingAsyncCalls.values.forEach { pending ->
            mainHandler.post {
                try {
                    pending.error("DISPOSED", "WebView disposed before async JavaScript completed", null)
                } catch (_: Throwable) {
                }
            }
        }
        pendingAsyncCalls.clear()
        webView.removeJavascriptInterface("__bbcAsyncBridge")
        webView.stopLoading()
        webView.destroy()
    }
}
