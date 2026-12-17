import AVFoundation
import CommonCrypto
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var privacyBlurView: UIVisualEffectView?
  private let iconChannelName = "com.vn.hifi/icon"
  private let mediaChannelName = "com.vn.hifi/media"
  private let cryptoChannelName = "com.vn.hifi/crypto"

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let messenger = engineBridge.applicationRegistrar.messenger()
    registerIconChannel(messenger: messenger)
    registerMediaChannel(messenger: messenger)
    registerCryptoChannel(messenger: messenger)
  }

  private func registerCryptoChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: cryptoChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleCryptoMethod(call: call, result: result)
    }
  }

  private func handleCryptoMethod(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "derivePbkdf2" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any],
          let password = args["password"] as? String,
          let saltData = args["salt"] as? FlutterStandardTypedData,
          let iterations = args["iterations"] as? Int,
          let keyLength = args["keyLength"] as? Int,
          iterations > 0,
          keyLength > 0 else {
      result(FlutterError(code: "INVALID_ARGS", message: "Missing or invalid PBKDF2 arguments.", details: nil))
      return
    }
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let derived = self?.derivePbkdf2(
        password: password,
        salt: saltData.data,
        iterations: iterations,
        keyLength: keyLength
      )
      DispatchQueue.main.async {
        if let derived = derived {
          result(FlutterStandardTypedData(bytes: derived))
        } else {
          result(FlutterError(code: "PBKDF2_ERROR", message: "CCKeyDerivationPBKDF failed.", details: nil))
        }
      }
    }
  }

  private func derivePbkdf2(password: String, salt: Data, iterations: Int, keyLength: Int) -> Data? {
    let passwordBytes = Array(password.utf8)
    let saltBytes = [UInt8](salt)
    var derivedKey = [UInt8](repeating: 0, count: keyLength)
    let status = passwordBytes.withUnsafeBytes { passRaw in
      saltBytes.withUnsafeBytes { saltRaw in
        CCKeyDerivationPBKDF(
          CCPBKDFAlgorithm(kCCPBKDF2),
          passRaw.baseAddress?.assumingMemoryBound(to: Int8.self),
          passwordBytes.count,
          saltRaw.baseAddress?.assumingMemoryBound(to: UInt8.self),
          saltBytes.count,
          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
          UInt32(iterations),
          &derivedKey,
          keyLength
        )
      }
    }
    guard status == kCCSuccess else { return nil }
    return Data(derivedKey)
  }

  private func registerMediaChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: mediaChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleMediaMethod(call: call, result: result)
    }
  }

  private func handleMediaMethod(call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "extractVideoThumbnail" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let args = call.arguments as? [String: Any],
          let path = args["path"] as? String,
          !path.isEmpty else {
      result(nil)
      return
    }
    let maxSize = (args["maxSize"] as? Int) ?? 480
    let quality = (args["quality"] as? Int) ?? 75
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let data = self?.extractVideoThumbnail(path: path, maxSize: maxSize, quality: quality)
      DispatchQueue.main.async {
        result(data.map { FlutterStandardTypedData(bytes: $0) })
      }
    }
  }

  private func extractVideoThumbnail(path: String, maxSize: Int, quality: Int) -> Data? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    if maxSize > 0 {
      generator.maximumSize = CGSize(width: maxSize, height: maxSize)
    }
    let preferredTime = CMTime(seconds: 1.0, preferredTimescale: 600)
    let cgImage = (try? generator.copyCGImage(at: preferredTime, actualTime: nil))
      ?? (try? generator.copyCGImage(at: .zero, actualTime: nil))
    guard let image = cgImage else { return nil }
    let clampedQuality = min(max(quality, 1), 100)
    return UIImage(cgImage: image).jpegData(compressionQuality: CGFloat(clampedQuality) / 100.0)
  }

  private func registerIconChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: iconChannelName, binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleIconMethod(call: call, result: result)
    }
  }

  private func handleIconMethod(call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "setAppIcon":
      let iconId = extractIconId(from: call.arguments)
      applyAlternateIcon(iconId: iconId, result: result)
    case "getAppIcon":
      let current = UIApplication.shared.alternateIconName == "NotesIcon" ? "notes" : "calculator"
      result(current)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func extractIconId(from arguments: Any?) -> String? {
    if let dict = arguments as? [String: Any] {
      return dict["iconId"] as? String
    }
    return arguments as? String
  }

  private func applyAlternateIcon(iconId: String?, result: @escaping FlutterResult) {
    guard UIApplication.shared.supportsAlternateIcons else {
      result(false)
      return
    }
    let targetName: String?
    switch iconId {
    case "calculator":
      targetName = nil
    case "notes":
      targetName = "NotesIcon"
    default:
      result(false)
      return
    }
    UIApplication.shared.setAlternateIconName(targetName) { error in
      DispatchQueue.main.async {
        result(error == nil)
      }
    }
  }

  override func applicationWillResignActive(_ application: UIApplication) {
    super.applicationWillResignActive(application)
    showPrivacyBlur()
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    hidePrivacyBlur()
  }

  private func activeWindow() -> UIWindow? {
    if let window = self.window {
      return window
    }
    return UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }

  private func showPrivacyBlur() {
    guard privacyBlurView == nil, let window = activeWindow() else { return }
    let blurEffect = UIBlurEffect(style: .regular)
    let blurView = UIVisualEffectView(effect: blurEffect)
    blurView.frame = window.bounds
    blurView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(blurView)
    privacyBlurView = blurView
  }

  private func hidePrivacyBlur() {
    privacyBlurView?.removeFromSuperview()
    privacyBlurView = nil
  }
}
