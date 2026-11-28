import Flutter
import Foundation

final class OjinjinNanoPlugin: NSObject, FlutterPlugin {
  private let queue = DispatchQueue(
    label: "io.github.sanshanhyo.expiliplus.ojinjinnet", qos: .userInitiated
  )
  private var scorer: OjinjinNanoScorer?

  static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "io.github.sanshanhyo.expiliplus/ojinjinnet_nano",
      binaryMessenger: registrar.messenger()
    )
    registrar.addMethodCallDelegate(OjinjinNanoPlugin(), channel: channel)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "score" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let arguments = call.arguments as? [String: Any],
      let text = arguments["text"] as? String
    else {
      result(FlutterError(
        code: "invalid_arguments", message: "Missing comment text.", details: nil
      ))
      return
    }

    queue.async { [self] in
      do {
        let loadedScorer: OjinjinNanoScorer
        if let scorer = scorer {
          loadedScorer = scorer
        } else {
          loadedScorer = try OjinjinNanoScorer()
          scorer = loadedScorer
        }
        let score = try loadedScorer.score(text)
        DispatchQueue.main.async { result(score) }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "inference_failed", message: "Comment scoring failed.", details: nil
          ))
        }
      }
    }
  }
}
