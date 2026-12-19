import AVFoundation
import CommonCrypto
import Flutter
import PDFKit
import Photos
import UIKit
import UniformTypeIdentifiers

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
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "extractVideoThumbnail":
      guard let path = args["path"] as? String, !path.isEmpty else {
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
    case "requestMediaPermission":
      requestIosMediaPermission(result: result)
    case "listGalleryAlbums":
      let type = (args["type"] as? String) ?? "image"
      listIosGalleryAlbums(type: type, result: result)
    case "listGalleryMedia":
      let type = (args["type"] as? String) ?? "image"
      let albumId = args["albumId"] as? String
      let limit = (args["limit"] as? Int) ?? 60
      let offset = (args["offset"] as? Int) ?? 0
      listIosGalleryMedia(type: type, albumId: albumId, limit: limit, offset: offset, result: result)
    case "loadGalleryThumbnail":
      let uri = (args["uri"] as? String) ?? ""
      let size = (args["size"] as? Int) ?? 256
      loadIosGalleryThumbnail(localId: uri, size: size, result: result)
    case "copyUriToTemp":
      let uri = (args["uri"] as? String) ?? ""
      let fileName = args["fileName"] as? String
      copyIosAssetToTemp(localId: uri, fileName: fileName, result: result)
    case "deleteOriginalByUris":
      let uris = (args["uris"] as? [String]) ?? []
      let isDoc = (args["isDocument"] as? Bool) ?? false
      deleteIosOriginal(uris: uris, isDocument: isDoc, result: result)
    case "restoreMediaToGallery":
      let tempPlainPath = (args["tempPlainPath"] as? String) ?? ""
      let displayName = (args["displayName"] as? String) ?? "restored_file"
      let type = (args["type"] as? String) ?? "image"
      let albumTitle = args["albumTitle"] as? String
      let originalCreatedAt = (args["originalCreatedAt"] as? NSNumber)?.doubleValue
      restoreIosMedia(
        tempPlainPath: tempPlainPath,
        displayName: displayName,
        type: type,
        albumTitle: albumTitle,
        originalCreatedAt: originalCreatedAt,
        result: result
      )
    case "renderPdfPageCount":
      let path = (args["path"] as? String) ?? ""
      DispatchQueue.global(qos: .userInitiated).async {
        let count = PDFDocument(url: URL(fileURLWithPath: path))?.pageCount ?? 0
        DispatchQueue.main.async { result(count) }
      }
    case "renderPdfPage":
      let path = (args["path"] as? String) ?? ""
      let pageIndex = (args["pageIndex"] as? Int) ?? 0
      let targetWidth = CGFloat((args["targetWidth"] as? Int) ?? 1080)
      DispatchQueue.global(qos: .userInitiated).async {
        guard let doc = PDFDocument(url: URL(fileURLWithPath: path)),
              let page = doc.page(at: pageIndex) else {
          DispatchQueue.main.async { result(nil) }
          return
        }
        let bounds = page.bounds(for: .mediaBox)
        let clampedWidth = min(max(targetWidth, 360), 1800)
        let scale = clampedWidth / max(bounds.width, 1)
        let clampedHeight = min(max(bounds.height * scale, 1), 2800)
        let size = CGSize(width: clampedWidth, height: clampedHeight)
        let img = page.thumbnail(of: size, for: .mediaBox)
        let data = img.pngData()
        DispatchQueue.main.async {
          result(data.map { FlutterStandardTypedData(bytes: $0) })
        }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func requestIosMediaPermission(result: @escaping FlutterResult) {
    let handler: (PHAuthorizationStatus) -> Void = { status in
      DispatchQueue.main.async {
        let granted = status == .authorized || status == .limited
        result(granted ? "granted" : "denied")
      }
    }
    if #available(iOS 14, *) {
      PHPhotoLibrary.requestAuthorization(for: .readWrite, handler: handler)
    } else {
      PHPhotoLibrary.requestAuthorization(handler)
    }
  }

  private func listIosGalleryAlbums(type: String, result: @escaping FlutterResult) {
    DispatchQueue.global(qos: .userInitiated).async {
      let mediaType: PHAssetMediaType = type == "video" ? .video : .image
      let fetchOpts = PHFetchOptions()
      fetchOpts.predicate = NSPredicate(format: "mediaType == %d", mediaType.rawValue)
      var albums: [[String: Any]] = []
      let userAlbums = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: nil)
      userAlbums.enumerateObjects { collection, _, _ in
        let count = PHAsset.fetchAssets(in: collection, options: fetchOpts).count
        if count > 0 {
          albums.append([
            "id": collection.localIdentifier,
            "name": collection.localizedTitle ?? "Album",
            "count": count,
          ])
        }
      }
      DispatchQueue.main.async { result(albums) }
    }
  }

  private func listIosGalleryMedia(
    type: String,
    albumId: String?,
    limit: Int,
    offset: Int,
    result: @escaping FlutterResult
  ) {
    DispatchQueue.global(qos: .userInitiated).async {
      let mediaType: PHAssetMediaType = type == "video" ? .video : .image
      let opts = PHFetchOptions()
      opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
      opts.predicate = NSPredicate(format: "mediaType == %d", mediaType.rawValue)

      let assets: PHFetchResult<PHAsset>
      var resolvedAlbumName: String? = nil
      if let albumId = albumId, !albumId.isEmpty,
         let col = PHAssetCollection.fetchAssetCollections(withLocalIdentifiers: [albumId], options: nil).firstObject {
        resolvedAlbumName = col.localizedTitle
        assets = PHAsset.fetchAssets(in: col, options: opts)
      } else {
        assets = PHAsset.fetchAssets(with: opts)
      }

      var items: [[String: Any?]] = []
      let end = min(offset + limit, assets.count)
      if offset < end {
        for i in offset..<end {
          let asset = assets.object(at: i)
          let res = PHAssetResource.assetResources(for: asset).first
          let filename = res?.originalFilename ?? (type == "video" ? "video_\(i).mp4" : "photo_\(i).jpg")
          let sizeBytes = (res?.value(forKey: "fileSize") as? NSNumber)?.int64Value ?? 0
          let dateMs = asset.creationDate.map { Int64($0.timeIntervalSince1970 * 1000.0) }
          items.append([
            "uri": asset.localIdentifier,
            "displayName": filename,
            "mimeType": type == "video" ? "video/mp4" : "image/jpeg",
            "sizeBytes": sizeBytes,
            "durationMs": type == "video" ? Int64(asset.duration * 1000.0) : nil,
            "relativePath": nil,
            "albumName": resolvedAlbumName,
            "dateTaken": dateMs,
          ])
        }
      }
      DispatchQueue.main.async { result(items) }
    }
  }

  private func loadIosGalleryThumbnail(localId: String, size: Int, result: @escaping FlutterResult) {
    guard !localId.isEmpty,
          let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil).firstObject else {
      result(nil)
      return
    }
    let opts = PHImageRequestOptions()
    opts.isNetworkAccessAllowed = true
    opts.deliveryMode = .highQualityFormat
    PHImageManager.default().requestImage(
      for: asset,
      targetSize: CGSize(width: size, height: size),
      contentMode: .aspectFill,
      options: opts
    ) { image, _ in
      DispatchQueue.main.async {
        let data = image?.jpegData(compressionQuality: 0.75)
        result(data.map { FlutterStandardTypedData(bytes: $0) })
      }
    }
  }

  private func copyIosAssetToTemp(localId: String, fileName: String?, result: @escaping FlutterResult) {
    guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil).firstObject,
          let resource = PHAssetResource.assetResources(for: asset).first else {
      result(FlutterError(code: "NOT_FOUND", message: "Asset not found.", details: nil))
      return
    }
    let safeName = (fileName ?? resource.originalFilename).replacingOccurrences(of: "/", with: "_")
    let destUrl = FileManager.default.temporaryDirectory.appendingPathComponent("vault_import_\(UUID().uuidString)_\(safeName)")
    let opts = PHAssetResourceRequestOptions()
    opts.isNetworkAccessAllowed = true
    PHAssetResourceManager.default().writeData(for: resource, toFile: destUrl, options: opts) { error in
      DispatchQueue.main.async {
        if let error = error {
          result(FlutterError(code: "COPY_FAILED", message: error.localizedDescription, details: nil))
        } else {
          result(destUrl.path)
        }
      }
    }
  }

  private func deleteIosOriginal(uris: [String], isDocument: Bool, result: @escaping FlutterResult) {
    if uris.isEmpty {
      result("deleted")
      return
    }
    if isDocument {
      DispatchQueue.global(qos: .userInitiated).async {
        var allOk = true
        for path in uris {
          let url = URL(fileURLWithPath: path)
          if (try? FileManager.default.removeItem(at: url)) == nil {
            allOk = false
          }
        }
        DispatchQueue.main.async { result(allOk ? "deleted" : "partial") }
      }
      return
    }
    let assets = PHAsset.fetchAssets(withLocalIdentifiers: uris, options: nil)
    PHPhotoLibrary.shared().performChanges({
      PHAssetChangeRequest.deleteAssets(assets)
    }) { success, _ in
      DispatchQueue.main.async {
        result(success ? "deleted" : "userCancelled")
      }
    }
  }

  private func restoreIosMedia(
    tempPlainPath: String,
    displayName: String,
    type: String,
    albumTitle: String?,
    originalCreatedAt: Double?,
    result: @escaping FlutterResult
  ) {
    let url = URL(fileURLWithPath: tempPlainPath)
    if type != "image" && type != "video" {
      let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
      let destDir = docs.appendingPathComponent("Restored", isDirectory: true)
      try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
      let destUrl = destDir.appendingPathComponent(displayName)
      try? FileManager.default.removeItem(at: destUrl)
      do {
        try FileManager.default.copyItem(at: url, to: destUrl)
        result(destUrl.path)
      } catch {
        result(FlutterError(code: "RESTORE_FAILED", message: error.localizedDescription, details: nil))
      }
      return
    }

    PHPhotoLibrary.shared().performChanges({
      let request = type == "video"
        ? PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
        : PHAssetChangeRequest.creationRequestForAssetFromImage(atFileURL: url)
      if let ms = originalCreatedAt, ms > 0 {
        request?.creationDate = Date(timeIntervalSince1970: ms / 1000.0)
      }
      if let title = albumTitle, !title.isEmpty,
         let placeholder = request?.placeholderForCreatedAsset {
        let fetchOpts = PHFetchOptions()
        fetchOpts.predicate = NSPredicate(format: "title == %@", title)
        if let col = PHAssetCollection.fetchAssetCollections(with: .album, subtype: .any, options: fetchOpts).firstObject {
          PHAssetCollectionChangeRequest(for: col)?.addAssets([placeholder] as NSArray)
        }
      }
    }) { success, error in
      DispatchQueue.main.async {
        if success {
          result(albumTitle ?? "Photos")
        } else {
          result(FlutterError(code: "RESTORE_FAILED", message: error?.localizedDescription, details: nil))
        }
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
