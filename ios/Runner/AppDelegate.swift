import Flutter
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var pendingPickResult: FlutterResult?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    if #available(iOS 10.0, *) {
      UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()

    let deviceChannel = FlutterMethodChannel(
      name: "murajaah_hifz/device_info",
      binaryMessenger: messenger
    )
    deviceChannel.setMethodCallHandler { call, result in
      if call.method == "getLocalTimezone" {
        result.success(TimeZone.current.identifier)
      } else {
        result.notImplemented()
      }
    }

    let backupChannel = FlutterMethodChannel(
      name: "murajaah_hifz/backup",
      binaryMessenger: messenger
    )
    backupChannel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { return }
      switch call.method {
      case "saveBackupFile":
        guard let args = call.arguments as? [String: Any],
              let fileName = args["fileName"] as? String,
              let content = args["content"] as? String else {
          result(FlutterError(code: "BAD_ARGS", message: "Missing fileName or content", details: nil))
          return
        }
        self.presentShareBackup(fileName: fileName, content: content, result: result)
      case "pickBackupFile":
        self.presentDocumentPicker(result: result)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func topViewController() -> UIViewController? {
    var root = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first(where: { $0.isKeyWindow })?.rootViewController
    while let presented = root?.presentedViewController {
      root = presented
    }
    return root
  }

  private func presentShareBackup(fileName: String, content: String, result: @escaping FlutterResult) {
    let tempUrl = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
    do {
      try content.write(to: tempUrl, atomically: true, encoding: .utf8)
    } catch {
      result(FlutterError(code: "WRITE_FAILED", message: error.localizedDescription, details: nil))
      return
    }
    guard let vc = topViewController() else {
      result(FlutterError(code: "NO_VC", message: "Unable to present share sheet.", details: nil))
      return
    }
    let activity = UIActivityViewController(activityItems: [tempUrl], applicationActivities: nil)
    if let popover = activity.popoverPresentationController {
      popover.sourceView = vc.view
      popover.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.midY, width: 0, height: 0)
    }
    activity.completionWithItemsHandler = { _, completed, _, err in
      if let err = err {
        result(FlutterError(code: "SHARE_FAILED", message: err.localizedDescription, details: nil))
      } else {
        result(completed ? fileName : nil)
      }
    }
    vc.present(activity, animated: true)
  }

  private func presentDocumentPicker(result: @escaping FlutterResult) {
    guard let vc = topViewController() else {
      result(FlutterError(code: "NO_VC", message: "Unable to present file picker.", details: nil))
      return
    }
    pendingPickResult?(nil)
    pendingPickResult = result
    let picker: UIDocumentPickerViewController
    if #available(iOS 14.0, *) {
      picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .plainText], asCopy: true)
    } else {
      picker = UIDocumentPickerViewController(documentTypes: ["public.json", "public.plain-text"], in: .import)
    }
    picker.delegate = self
    picker.allowsMultipleSelection = false
    vc.present(picker, animated: true)
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    let callback = pendingPickResult
    pendingPickResult = nil
    guard let url = urls.first else {
      callback?(nil)
      return
    }
    let scoped = url.startAccessingSecurityScopedResource()
    defer {
      if scoped { url.stopAccessingSecurityScopedResource() }
    }
    do {
      let text = try String(contentsOf: url, encoding: .utf8)
      callback?(text)
    } catch {
      callback?(FlutterError(code: "READ_FAILED", message: error.localizedDescription, details: nil))
    }
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    let callback = pendingPickResult
    pendingPickResult = nil
    callback?(nil)
  }
}
