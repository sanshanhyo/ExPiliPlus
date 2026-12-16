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
    if call.method == "unload" {
      queue.async { [self] in
        scorer = nil
        DispatchQueue.main.async { result(nil) }
      }
      return
    }
    guard call.method == "score" || call.method == "scores" else {
      result(FlutterMethodNotImplemented)
      return
    }
    guard let arguments = call.arguments as? [String: Any] else {
      invalidArguments(result)
      return
    }
    let texts: [String]
    if call.method == "score", let text = arguments["text"] as? String {
      texts = [text]
    } else if call.method == "scores", let batch = arguments["texts"] as? [String],
      batch.count <= OjinjinNanoScorer.maximumBatchSize {
      texts = batch
    } else {
      invalidArguments(result)
      return
    }
    if texts.isEmpty {
      result([Double]())
      return
    }
    let single = call.method == "score"
    queue.async { [self] in
      guard texts.allSatisfy({ $0.utf8.count <= 131_072 }) else {
        DispatchQueue.main.async { self.invalidArguments(result) }
        return
      }
      do {
        let directory = try FileManager.default.url(
          for: .applicationSupportDirectory, in: .userDomainMask,
          appropriateFor: nil, create: false
        ).appendingPathComponent("models/ojinjinnet-nano-v1.4.0", isDirectory: true)
        guard FileManager.default.fileExists(
          atPath: directory.appendingPathComponent("model_int8.onnx").path
        ), FileManager.default.fileExists(
          atPath: directory.appendingPathComponent("vocab.txt").path
        ) else {
          scorer = nil
          DispatchQueue.main.async {
            result(FlutterError(
              code: "model_not_ready", message: "Comment model is unavailable.", details: nil
            ))
          }
          return
        }
        let loadedScorer: OjinjinNanoScorer
        if let scorer = scorer {
          loadedScorer = scorer
        } else {
          loadedScorer = try OjinjinNanoScorer(modelDirectory: directory)
          scorer = loadedScorer
        }
        let scores = try loadedScorer.scores(texts)
        DispatchQueue.main.async {
          if single {
            result(scores[0])
          } else {
            result(scores)
          }
        }
      } catch {
        DispatchQueue.main.async {
          result(FlutterError(
            code: "inference_failed", message: "Comment scoring failed.", details: nil
          ))
        }
      }
    }
  }

  private func invalidArguments(_ result: FlutterResult) {
    result(FlutterError(
      code: "invalid_arguments", message: "Invalid comment scoring request.", details: nil
    ))
  }
}
