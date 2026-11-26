import BackgroundTasks
import EventKit
import Flutter
import UIKit
import WebKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var calendarChannel: FlutterMethodChannel?
  private var systemChannel: FlutterMethodChannel?
  private var webViewAdminChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BbcStudentNativeBridges") else {
      return
    }
    let messenger = registrar.messenger()

    calendarChannel = NativeCalendarBridgeIOS.register(with: messenger)
    systemChannel = NativeSystemBridgeIOS.register(with: messenger)
    webViewAdminChannel = IsolatedWebViewFactoryIOS.registerAdminChannel(with: messenger)

    let webViewFactory = IsolatedWebViewFactoryIOS(messenger: messenger)
    registrar.register(webViewFactory, withId: IsolatedWebViewFactoryIOS.viewType)
  }
}

private enum NativeCalendarBridgeIOS {
  static let channelName = "ch.bbcag.student/calendar"
  private static let eventStore = EKEventStore()

  static func register(with messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "getAuthorizationStatus":
        result(authorizationStatusString())
      case "requestAccess":
        requestAccess(result: result)
      case "getCalendars":
        result(getCalendars())
      case "getEvents":
        let args = call.arguments as? [String: Any]
        let calendarIds = (args?["calendarIds"] as? [Any])?.map { "\($0)" }
        let startMs = (args?["startMs"] as? NSNumber)?.int64Value
        let endMs = (args?["endMs"] as? NSNumber)?.int64Value
        guard let startMs, let endMs else {
          result(FlutterError(code: "INVALID_ARGS", message: "startMs and endMs are required", details: nil))
          return
        }
        result(getEvents(calendarIds: calendarIds, startMs: startMs, endMs: endMs))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    return channel
  }

  private static func authorizationStatusString() -> String {
    let status = EKEventStore.authorizationStatus(for: .event)
    if #available(iOS 17.0, *) {
      switch status {
      case .fullAccess, .authorized:
        return "granted"
      case .denied, .restricted, .writeOnly:
        return "denied"
      case .notDetermined:
        return "notDetermined"
      @unknown default:
        return "denied"
      }
    } else {
      switch status {
      case .authorized:
        return "granted"
      case .denied, .restricted:
        return "denied"
      case .notDetermined:
        return "notDetermined"
      @unknown default:
        return "denied"
      }
    }
  }

  private static func requestAccess(result: @escaping FlutterResult) {
    if #available(iOS 17.0, *) {
      eventStore.requestFullAccessToEvents { granted, _ in
        DispatchQueue.main.async {
          result(granted)
        }
      }
    } else {
      eventStore.requestAccess(to: .event) { granted, _ in
        DispatchQueue.main.async {
          result(granted)
        }
      }
    }
  }

  private static func isOutlookSource(_ source: EKSource?) -> Bool {
    guard let source else { return false }
    if source.sourceType == .exchange { return true }
    let title = source.title.lowercased()
    return title.contains("exchange")
      || title.contains("outlook")
      || title.contains("microsoft")
      || title.contains("office")
  }

  private static func colorHex(_ cgColor: CGColor?) -> String? {
    guard let cgColor, let components = cgColor.components, components.count >= 3 else {
      return nil
    }
    let r = Int(max(0, min(255, round(components[0] * 255))))
    let g = Int(max(0, min(255, round(components[1] * 255))))
    let b = Int(max(0, min(255, round(components[2] * 255))))
    return String(format: "#%02X%02X%02X", r, g, b)
  }

  private static func getCalendars() -> [[String: Any?]] {
    guard authorizationStatusString() == "granted" else { return [] }
    return eventStore.calendars(for: .event).map { cal in
      [
        "id": cal.calendarIdentifier,
        "title": cal.title,
        "sourceTitle": cal.source?.title ?? "",
        "colorHex": colorHex(cal.cgColor),
        "isOutlookSource": isOutlookSource(cal.source),
      ]
    }
  }

  private static func getEvents(calendarIds: [String]?, startMs: Int64, endMs: Int64) -> [[String: Any?]] {
    guard authorizationStatusString() == "granted" else { return [] }
    let allCalendars = eventStore.calendars(for: .event)
    let selectedCalendars: [EKCalendar]
    if let calendarIds {
      if calendarIds.isEmpty { return [] }
      let idSet = Set(calendarIds)
      selectedCalendars = allCalendars.filter { idSet.contains($0.calendarIdentifier) }
      if selectedCalendars.isEmpty { return [] }
    } else {
      selectedCalendars = allCalendars
    }

    let startDate = Date(timeIntervalSince1970: Double(startMs) / 1000.0)
    let endDate = Date(timeIntervalSince1970: Double(endMs) / 1000.0)
    let predicate = eventStore.predicateForEvents(withStart: startDate, end: endDate, calendars: selectedCalendars)
    return eventStore.events(matching: predicate).map { event in
      let start = Int64((event.startDate?.timeIntervalSince1970 ?? 0) * 1000.0)
      let end = Int64((event.endDate?.timeIntervalSince1970 ?? 0) * 1000.0)
      return [
        "id": "\(event.eventIdentifier ?? UUID().uuidString)_\(start)",
        "calendarId": event.calendar.calendarIdentifier,
        "calendarTitle": event.calendar.title,
        "title": event.title ?? "",
        "location": event.location,
        "notes": event.notes,
        "startMs": start,
        "endMs": end,
        "isAllDay": event.isAllDay,
        "isOutlookSource": isOutlookSource(event.calendar.source),
        "url": event.url?.absoluteString,
      ]
    }
  }
}

private enum NativeSystemBridgeIOS {
  static let channelName = "ch.bbcag.student/system"
  private static let refreshIdentifier = "ch.bbcag.student.refresh"

  static func register(with messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: channelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "isLowPowerMode":
        result(ProcessInfo.processInfo.isLowPowerModeEnabled)
      case "scheduleBackgroundRefresh":
        let args = call.arguments as? [String: Any]
        let minutes = (args?["earliestDelayMinutes"] as? NSNumber)?.intValue ?? 15
        let request = BGAppRefreshTaskRequest(identifier: refreshIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: Double(max(15, minutes)) * 60.0)
        do {
          try BGTaskScheduler.shared.submit(request)
          result(true)
        } catch {
          result(false)
        }
      case "cancelBackgroundRefresh":
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: refreshIdentifier)
        result(true)
      case "openFile":
        let args = call.arguments as? [String: Any]
        guard let path = args?["path"] as? String, !path.isEmpty, FileManager.default.fileExists(atPath: path) else {
          result(false)
          return
        }
        let fileURL = URL(fileURLWithPath: path)
        DispatchQueue.main.async {
          let activityVC = UIActivityViewController(activityItems: [fileURL], applicationActivities: nil)
          if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
             let rootVC = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController {
            rootVC.present(activityVC, animated: true)
            result(true)
          } else {
            result(false)
          }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    return channel
  }
}

private final class IsolatedWebViewFactoryIOS: NSObject, FlutterPlatformViewFactory {
  static let viewType = "ch.bbcag.student/isolated_webview"
  static let adminChannel = "ch.bbcag.student/isolated_webview_admin"

  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  static func registerAdminChannel(with messenger: FlutterBinaryMessenger) -> FlutterMethodChannel {
    let channel = FlutterMethodChannel(name: adminChannel, binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "clearProfileData":
        let dataTypes = WKWebsiteDataStore.allWebsiteDataTypes()
        WKWebsiteDataStore.default().removeData(ofTypes: dataTypes, modifiedSince: .distantPast) {
          result(true)
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    return channel
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let params = args as? [String: Any] ?? [:]
    return IsolatedWebViewIOS(frame: frame, messenger: messenger, viewId: viewId, creationParams: params)
  }
}

private final class IsolatedWebViewIOS: NSObject, FlutterPlatformView, WKNavigationDelegate {
  private let webView: WKWebView
  private let channel: FlutterMethodChannel
  private let interceptSchemes: Set<String>
  private let interceptHost: String?
  private let interceptPathPrefix: String?

  init(
    frame: CGRect,
    messenger: FlutterBinaryMessenger,
    viewId: Int64,
    creationParams: [String: Any]
  ) {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()

    self.webView = WKWebView(frame: frame, configuration: config)
    self.channel = FlutterMethodChannel(
      name: "\(IsolatedWebViewFactoryIOS.viewType)_\(viewId)",
      binaryMessenger: messenger
    )
    let schemes = (creationParams["interceptSchemes"] as? [Any])?.map { "\($0)".lowercased() } ?? []
    self.interceptSchemes = Set(schemes)
    self.interceptHost = (creationParams["interceptHost"] as? String)?.lowercased()
    self.interceptPathPrefix = creationParams["interceptPathPrefix"] as? String

    super.init()
    self.webView.navigationDelegate = self
    if let ua = creationParams["userAgent"] as? String, !ua.isEmpty {
      self.webView.customUserAgent = ua
    }

    self.channel.setMethodCallHandler { [weak self] call, result in
      self?.handleMethodCall(call, result: result)
    }

    if let initialUrl = creationParams["initialUrl"] as? String, let url = URL(string: initialUrl) {
      self.webView.load(URLRequest(url: url))
    }
  }

  func view() -> UIView {
    webView
  }

  private func handleMethodCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    switch call.method {
    case "loadUrl":
      guard let urlString = args?["url"] as? String, let url = URL(string: urlString) else {
        result(FlutterError(code: "INVALID_ARGS", message: "url is required", details: nil))
        return
      }
      var request = URLRequest(url: url)
      if let headers = args?["headers"] as? [String: String] {
        for (k, v) in headers {
          request.setValue(v, forHTTPHeaderField: k)
        }
      }
      webView.load(request)
      result(true)
    case "evaluateJavascript":
      guard let script = args?["script"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "script is required", details: nil))
        return
      }
      webView.evaluateJavaScript(script) { value, error in
        if let error {
          result(FlutterError(code: "JS_ERROR", message: error.localizedDescription, details: nil))
        } else if let value {
          result("\(value)")
        } else {
          result(nil)
        }
      }
    case "callAsyncJavaScript":
      guard let functionBody = args?["functionBody"] as? String else {
        result(FlutterError(code: "INVALID_ARGS", message: "functionBody is required", details: nil))
        return
      }
      let jsArgs = args?["arguments"] as? [String: Any] ?? [:]
      webView.callAsyncJavaScript(functionBody, arguments: jsArgs, in: nil, in: .page) { evalResult in
        switch evalResult {
        case .success(let value):
          result(value)
        case .failure(let error):
          result(FlutterError(code: "JS_ERROR", message: error.localizedDescription, details: nil))
        }
      }
    case "reload":
      webView.reload()
      result(true)
    case "goBack":
      if webView.canGoBack {
        webView.goBack()
        result(true)
      } else {
        result(false)
      }
    case "canGoBack":
      result(webView.canGoBack)
    case "goForward":
      if webView.canGoForward {
        webView.goForward()
        result(true)
      } else {
        result(false)
      }
    case "canGoForward":
      result(webView.canGoForward)
    case "getCurrentUrl":
      result(webView.url?.absoluteString)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
    if let url = webView.url?.absoluteString {
      channel.invokeMethod("onPageStarted", arguments: ["url": url])
    }
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
    if let url = webView.url?.absoluteString {
      channel.invokeMethod("onPageFinished", arguments: ["url": url])
    }
  }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    channel.invokeMethod("onWebResourceError", arguments: [
      "url": webView.url?.absoluteString as Any,
      "errorCode": (error as NSError).code,
      "description": error.localizedDescription,
    ])
  }

  func webView(
    _ webView: WKWebView,
    decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
  ) {
    guard let url = navigationAction.request.url else {
      decisionHandler(.allow)
      return
    }
    let urlString = url.absoluteString
    let scheme = url.scheme?.lowercased() ?? ""
    let host = url.host?.lowercased() ?? ""
    let path = url.path
    let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true

    let matchesScheme = interceptSchemes.contains(scheme)
    let matchesHost = interceptHost != nil
      && host == interceptHost
      && (interceptPathPrefix == nil || path.hasPrefix(interceptPathPrefix!))

    if matchesScheme || matchesHost {
      channel.invokeMethod("onInterceptedUrl", arguments: [
        "url": urlString,
        "scheme": scheme,
        "isMainFrame": isMainFrame,
      ])
      decisionHandler(.cancel)
      return
    }

    channel.invokeMethod("onNavigationRequest", arguments: [
      "url": urlString,
      "isMainFrame": isMainFrame,
    ])
    decisionHandler(.allow)
  }
}
