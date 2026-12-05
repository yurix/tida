import Flutter
import UIKit
import Vision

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
      if call.method == "storage" {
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
