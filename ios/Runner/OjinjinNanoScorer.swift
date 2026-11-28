import Foundation

final class OjinjinNanoScorer {
  private let session: OjinjinNanoSession
  private let tokenizer: OjinjinNanoTokenizer

  init(bundle: Bundle = .main) throws {
    guard let modelURL = bundle.url(
      forResource: "model_int8", withExtension: "onnx", subdirectory: "OjinjinNanoAssets"
    ), let vocabURL = bundle.url(
      forResource: "vocab", withExtension: "txt", subdirectory: "OjinjinNanoAssets"
    ) else {
      throw ScoringError.missingResources
    }

    tokenizer = try OjinjinNanoTokenizer(vocabURL: vocabURL)
    session = try OjinjinNanoSession(modelPath: modelURL.path)
  }

  func score(_ text: String) throws -> Double {
    let tokenIDs = tokenizer.encode(text)
    let logit = try session.logit(tokenIDs: tokenIDs.map(NSNumber.init(value:))).doubleValue
    guard logit.isFinite else {
      throw ScoringError.invalidOutput
    }
    let scalar = logit
    // This is the model's text-only sigmoid score; metadata fusion is not used.
    let score = scalar >= 0
      ? 1 / (1 + exp(-scalar))
      : exp(scalar) / (1 + exp(scalar))
    guard score.isFinite else {
      throw ScoringError.invalidOutput
    }
    return score
  }

  private enum ScoringError: Error {
    case missingResources
    case invalidOutput
  }
}
