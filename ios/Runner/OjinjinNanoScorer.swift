import Foundation

final class OjinjinNanoScorer {
  static let maximumBatchSize = 32

  private let session: OjinjinNanoSession
  private let tokenizer: OjinjinNanoTokenizer

  init(modelDirectory: URL) throws {
    let modelURL = modelDirectory.appendingPathComponent("model_int8.onnx")
    let vocabURL = modelDirectory.appendingPathComponent("vocab.txt")
    guard FileManager.default.fileExists(atPath: modelURL.path),
      FileManager.default.fileExists(atPath: vocabURL.path)
    else {
      throw ScoringError.missingResources
    }

    tokenizer = try OjinjinNanoTokenizer(vocabURL: vocabURL)
    session = try OjinjinNanoSession(modelPath: modelURL.path)
  }

  func score(_ text: String) throws -> Double {
    try scores([text])[0]
  }

  func scores(_ texts: [String]) throws -> [Double] {
    guard texts.count <= Self.maximumBatchSize else {
      throw ScoringError.invalidBatch
    }
    guard !texts.isEmpty else { return [] }
    let tokenRows = texts.map { tokenizer.encode($0) }
    var buckets: [Int: [Int]] = [:]
    for (index, row) in tokenRows.enumerated() {
      let boundary = row.count <= 32 ? 32 : row.count <= 64 ? 64 : row.count <= 128 ? 128 : 192
      buckets[boundary, default: []].append(index)
    }

    var result = [Double](repeating: 0, count: texts.count)
    // Match upstream length buckets so a long comment does not pad every short row.
    for boundary in buckets.keys.sorted() {
      guard let indices = buckets[boundary] else { continue }
      let rows = indices.map { tokenRows[$0].map(NSNumber.init(value:)) }
      let logits = try session.logits(tokenRows: rows, padID: tokenizer.padID)
      guard logits.count == indices.count else {
        throw ScoringError.invalidOutput
      }
      for (index, logit) in zip(indices, logits) {
        result[index] = try sigmoid(logit.doubleValue)
      }
    }
    return result
  }

  private func sigmoid(_ scalar: Double) throws -> Double {
    guard scalar.isFinite else { throw ScoringError.invalidOutput }
    // This is the model's text-only sigmoid score; metadata fusion is not used.
    let score = scalar >= 0
      ? 1 / (1 + exp(-scalar))
      : exp(scalar) / (1 + exp(scalar))
    guard score.isFinite else { throw ScoringError.invalidOutput }
    return score
  }

  private enum ScoringError: Error {
    case missingResources
    case invalidBatch
    case invalidOutput
  }
}
