import Flutter
import UIKit
import Vision
import ImageIO

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "TidaLocal") else { return }
    FlutterMethodChannel(name: "tida/local", binaryMessenger: registrar.messenger()).setMethodCallHandler { call, result in
      if call.method == "fileMetadata", let path = call.arguments as? String {
        DispatchQueue.global(qos: .utility).async {
          var fields: [String: String] = [:]
          if let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
             let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] {
            let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any]
            let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any]
            for key in ["Make", "Model", "Software"] { fields[key] = tiff?[key] as? String }
            for key in ["ExposureTime", "FNumber"] { fields[key] = (exif?[key] as? NSNumber)?.stringValue }
          }
          DispatchQueue.main.async { result(fields) }
        }
      } else if call.method == "storage" {
        let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
        if let total = attrs?[.systemSize], let free = attrs?[.systemFreeSize] {
          result([total, free])
        } else { result(nil) }
      } else if call.method == "ocr", let bytes = call.arguments as? FlutterStandardTypedData {
        DispatchQueue.global(qos: .utility).async {
          let request = VNRecognizeTextRequest()
          request.recognitionLevel = .accurate
          do {
            try VNImageRequestHandler(data: bytes.data).perform([request])
            let lines: [[Any]] = (request.results ?? []).compactMap { observation in
              guard let text = observation.topCandidates(1).first?.string else { return nil }
              return [text, 1-observation.boundingBox.maxY, 1-observation.boundingBox.minY]
            }
            DispatchQueue.main.async { result(lines) }
          } catch { DispatchQueue.main.async { result(nil) } }
        }
      } else { result(FlutterMethodNotImplemented) }
    }
  }
}
