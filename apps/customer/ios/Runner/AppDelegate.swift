import Flutter
import UIKit
import UniformTypeIdentifiers
import CryptoKit
import Darwin

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var adsConfigurationChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let exportRegistrar = engineBridge.pluginRegistry.registrar(forPlugin: "P4UAccountExportSave") {
      P4UAccountExportSavePlugin.register(with: exportRegistrar)
    }
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "P4UCustomerAdConfiguration") else { return }
    let channel = FlutterMethodChannel(
      name: "net.planext4u/customer_admob_configuration",
      binaryMessenger: registrar.messenger()
    )
    adsConfigurationChannel = channel
    channel.setMethodCallHandler { call, result in
      guard call.method == "configuration" else { result(FlutterMethodNotImplemented); return }
      let info = Bundle.main.infoDictionary ?? [:]
      let appID = info["GADApplicationIdentifier"] as? String ?? ""
      let environment = info["P4UAdEnvironment"] as? String ?? ""
      let approved = info["P4UAdProductionApproved"] as? String == "YES"
        && info["P4UAdApprovedAppID"] as? String == appID
        && environment == "production"
      result(["platform": "iOS", "app_id": appID, "environment": environment,
              "approved_for_production": approved])
    }
  }
}

// Explicit Files-folder export. No Documents exposure, directory enumeration,
// persistent bookmark, URL opening, or automatic share is enabled.
private final class P4UAccountExportSavePlugin: NSObject, FlutterPlugin, UIDocumentPickerDelegate {
  private let registrar: FlutterPluginRegistrar
  private let channel: FlutterMethodChannel
  private let worker = DispatchQueue(label: "net.planext4u.account-export-save", qos: .userInitiated)
  private var pending: Pending?
  private final class Pending {
    init(id: String, data: Data, name: String, expiry: Date, result: @escaping FlutterResult) {
      self.id = id; self.data = data; self.name = name; self.expiry = expiry; self.result = result
    }
    let id: String, name: String
    var data: Data
    let expiry: Date
    let result: FlutterResult
    let lock = NSLock()
    var cancelled = false, committed = false, completed = false, writing = false
    var partial: URL?
    var cancelReplies: [FlutterResult] = []
    weak var picker: UIDocumentPickerViewController?
    func invalid() -> Bool {
      lock.lock(); defer { lock.unlock() }
      return cancelled || completed || expiry <= Date()
    }
  }
  private init(registrar: FlutterPluginRegistrar, channel: FlutterMethodChannel) {
    self.registrar = registrar; self.channel = channel
    super.init()
  }
  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "net.planext4u/account_export_save", binaryMessenger: registrar.messenger())
    let instance = P4UAccountExportSavePlugin(registrar: registrar, channel: channel)
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    registrar.publish(instance)
  }
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "cancel" {
      let id = (call.arguments as? [String: Any])?["request_id"] as? String
      if let p = pending, p.id == id { cancel(p, reply: result) } else { result(nil) }
      return
    }
    guard call.method == "save" else { result(FlutterMethodNotImplemented); return }
    guard pending == nil, let host = registrar.viewController, host.presentedViewController == nil else {
      result(FlutterError(code: "EXPORT_SAVE_BUSY", message: "A file save is unavailable right now.", details: nil)); return
    }
    guard let args = call.arguments as? [String: Any],
          let id = args["request_id"] as? String, matches("^[a-f0-9-]{36}$", id),
          let typed = args["bytes"] as? FlutterStandardTypedData,
          let length = args["byte_length"] as? NSNumber, length.intValue == typed.data.count,
          typed.data.count > 0, typed.data.count <= 32 << 20,
          let name = args["file_name"] as? String, matches("^[A-Za-z0-9][A-Za-z0-9._ -]{0,123}\\.zip$", name), !name.contains(".."),
          let expected = args["sha256"] as? String, matches("^[a-f0-9]{64}$", expected),
          let expiry = args["expires_at_ms"] as? NSNumber else {
      result(FlutterError(code: "EXPORT_SAVE_INVALID", message: "The export could not be verified.", details: nil)); return
    }
    let date = Date(timeIntervalSince1970: expiry.doubleValue / 1000)
    guard date > Date() else { result(FlutterError(code: "EXPORT_SAVE_INVALID", message: "The export expired.", details: nil)); return }
    let p = Pending(id: id, data: typed.data, name: name, expiry: date, result: result)
    pending = p
    worker.async {
      let hash = SHA256.hash(data: typed.data).map { String(format: "%02x", $0) }.joined()
      DispatchQueue.main.async {
        guard self.pending === p, !p.invalid() else { self.complete(p, saved: false, error: nil); return }
        guard hash == expected else { self.complete(p, saved: false, error: "EXPORT_SAVE_INVALID"); return }
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.delegate = self
        p.picker = picker
        host.present(picker, animated: true)
      }
    }
  }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    guard let p = pending, p.picker === controller else { return }
    cancel(p, reply: nil)
  }
  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let p = pending, p.picker === controller else { return }
    guard urls.count == 1, !p.invalid() else { cancel(p, reply: nil); return }
    let folder = urls[0]
    channel.invokeMethod("authorize", arguments: ["request_id": p.id]) { response in
      guard response as? Bool == true, self.pending === p, !p.invalid() else { self.cancel(p, reply: nil); return }
      p.lock.lock()
      if p.cancelled || p.completed { p.lock.unlock(); return }
      p.writing = true
      p.lock.unlock()
      self.worker.async { self.write(p, folder: folder) }
    }
  }
  private func write(_ p: Pending, folder: URL) {
    guard !p.invalid(), folder.startAccessingSecurityScopedResource() else {
      complete(p, saved: false, error: "EXPORT_SAVE_FAILED"); return
    }
    defer { folder.stopAccessingSecurityScopedResource() }
    var coordinatorError: NSError?
    var failure: Error?
    let destination = folder.appendingPathComponent(p.name, isDirectory: false)
    NSFileCoordinator().coordinate(writingItemAt: destination, options: [], error: &coordinatorError) { coordinated in
      do {
        if p.invalid() { throw SaveFailure.cancelled }
        let partial = coordinated.deletingLastPathComponent().appendingPathComponent(".p4u-export-\(UUID().uuidString).partial", isDirectory: false)
        let fd = Darwin.open(partial.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw SaveFailure.unavailable }
        p.lock.lock(); p.partial = partial; let body = p.data; p.lock.unlock()
        do {
          try body.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { throw SaveFailure.unavailable }
            var offset = 0
            while offset < raw.count {
              if p.invalid() { throw SaveFailure.cancelled }
              let count = Darwin.write(fd, base.advanced(by: offset), min(65536, raw.count - offset))
              if count < 0 && errno == EINTR { continue }
              guard count > 0 else { throw SaveFailure.unavailable }
              offset += count
            }
          }
          guard fsync(fd) == 0 else { throw SaveFailure.unavailable }
          Darwin.close(fd)
        } catch {
          Darwin.close(fd)
          throw error
        }
        p.lock.lock()
        defer { p.lock.unlock() }
        if p.cancelled || p.expiry <= Date() { throw SaveFailure.cancelled }
        // A unique destination and moveItem's no-overwrite semantics preserve
        // any previous user file. No directory contents are read or retained.
        let base = String(p.name.dropLast(4))
        let target = coordinated.deletingLastPathComponent().appendingPathComponent("\(base)-\(UUID().uuidString.prefix(8)).zip", isDirectory: false)
        try FileManager.default.moveItem(at: partial, to: target)
        p.committed = true
        p.partial = nil
      } catch { failure = error }
    }
    if coordinatorError != nil || failure != nil {
      let clean = cleanup(p)
      complete(p, saved: false, error: clean && p.invalid() ? nil : clean ? "EXPORT_SAVE_FAILED" : "EXPORT_SAVE_CLEANUP_FAILED")
    } else { complete(p, saved: true, error: nil) }
  }
  private func cleanup(_ p: Pending) -> Bool {
    p.lock.lock(); defer { p.lock.unlock() }
    if p.committed { return true }
    guard let file = p.partial else { return true }
    do { try FileManager.default.removeItem(at: file); p.partial = nil; return true } catch { return false }
  }
  private func cancel(_ p: Pending, reply: FlutterResult?) {
    p.lock.lock()
    if p.completed || p.committed { p.lock.unlock(); reply?(nil); return }
    p.cancelled = true
    if let callback = reply { p.cancelReplies.append(callback) }
    let writing = p.writing
    p.lock.unlock()
    p.picker?.dismiss(animated: true)
    if !writing {
      worker.async {
        let clean = self.cleanup(p)
        self.complete(p, saved: false, error: clean ? nil : "EXPORT_SAVE_CLEANUP_FAILED")
      }
    }
  }
  private func complete(_ p: Pending, saved: Bool, error: String?) {
    p.lock.lock()
    if p.completed { p.lock.unlock(); return }
    p.completed = true
    p.data = Data()
    let callbacks = p.cancelReplies
    p.cancelReplies.removeAll()
    p.lock.unlock()
    DispatchQueue.main.async {
      if self.pending === p { self.pending = nil }
      if let code = error {
        let failure = FlutterError(code: code, message: "The export save could not be confirmed.", details: nil)
        p.result(failure)
        for callback in callbacks { callback(failure) }
      } else {
        p.result(saved)
        for callback in callbacks { callback(nil) }
      }
    }
  }
  func applicationDidEnterBackground(_ application: UIApplication) {
    if let p = pending { cancel(p, reply: nil) }
  }
  func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    if let p = pending { cancel(p, reply: nil) }
  }
  private func matches(_ pattern: String, _ value: String) -> Bool {
    value.range(of: pattern, options: .regularExpression) != nil
  }
  private enum SaveFailure: Error { case cancelled, unavailable }
}
