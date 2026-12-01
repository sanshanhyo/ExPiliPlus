import Darwin
import Foundation

@main
struct BatchCheck {
  static func milliseconds(_ action: () throws -> Void) rethrows -> Double {
    let start = DispatchTime.now().uptimeNanoseconds
    try action()
    return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
  }

  static func percentile(_ values: [Double], _ fraction: Double) -> Double {
    let sorted = values.sorted()
    return sorted[Int((Double(sorted.count - 1) * fraction).rounded(.up))]
  }

  static func peakRSS() -> Int64 {
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return Int64(usage.ru_maxrss)
  }

  static func main() throws {
    guard (2...3).contains(CommandLine.arguments.count) else {
      fatalError("Usage: check_batch <downloaded-model-directory> [tokenizer-fixtures.json]")
    }
    let modelDirectory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
    var scorer: OjinjinNanoScorer!
    let rssBefore = peakRSS()
    let initialization = try milliseconds {
      scorer = try OjinjinNanoScorer(modelDirectory: modelDirectory)
    }
    let short = "哈哈哈太真实了笑死我了"
    let medium = "视频里把这段原理讲清楚了，我试过两次，结果和演示一致。希望下次可以补充一下具体的设置步骤。"
    let long = String(repeating: "这段视频讲述了一次普通生活中的经历，也展示了完整的过程和最后的结果。", count: 16)
    let samples = [short, medium, long, "怕的不是工具变强，是判断力变懒——这才是隐形成本。", "", "ＡＢＣé你好🙂"]
    let scalar = try samples.map { try scorer.score($0) }
    let batch = try scorer.scores(samples)
    let maxDifference = zip(scalar, batch).map { abs($0 - $1) }.max() ?? 0
    precondition(maxDifference < 0.000001, "Batch scores diverge from scalar scores")
    let empty = try scorer.scores([])
    precondition(empty.isEmpty)
    var rejectedOversize = false
    do {
      _ = try scorer.scores([String](repeating: short, count: 33))
    } catch {
      rejectedOversize = true
    }
    precondition(rejectedOversize, "Oversized batch was accepted")

    var fixtureMaxDifference = 0.0
    var thresholdDisagreements = 0
    var fixtureCount = 0
    if CommandLine.arguments.count == 3 {
      struct Fixture: Decodable { let text: String }
      let fixtureURL = URL(fileURLWithPath: CommandLine.arguments[2])
      let fixtures = try JSONDecoder().decode([Fixture].self, from: Data(contentsOf: fixtureURL))
      // Reverse the corpus to verify restoration of original row order across buckets.
      let texts = fixtures.reversed().map { $0.text }
      fixtureCount = texts.count
      let individualScores = try texts.map { try scorer.score($0) }
      var batchScores: [Double] = []
      for start in stride(from: 0, to: texts.count, by: 32) {
        batchScores.append(contentsOf: try scorer.scores(Array(texts[start..<min(start + 32, texts.count)])))
      }
      for (individual, batched) in zip(individualScores, batchScores) {
        fixtureMaxDifference = max(fixtureMaxDifference, abs(individual - batched))
        if (individual > 0.5) != (batched > 0.5) { thresholdDisagreements += 1 }
      }
      precondition(fixtureMaxDifference < 0.000001, "Fixture batch scores diverge")
      precondition(thresholdDisagreements == 0, "Default threshold decisions diverge")
    }

    var results: [[String: Any]] = []
    for count in [20, 50, 100] {
      for profile in ["typical", "all_long"] {
        let texts = (0..<count).map { index in
          profile == "all_long" ? long : index % 20 < 12 ? short : index % 20 < 17 ? medium : long
        }
        func runPage() throws -> [Double] {
          var output: [Double] = []
          for start in stride(from: 0, to: texts.count, by: OjinjinNanoScorer.maximumBatchSize) {
            output.append(contentsOf: try scorer.scores(Array(texts[start..<min(start + 32, texts.count)])))
          }
          return output
        }
        var scores: [Double] = []
        let first = try milliseconds { scores = try runPage() }
        for _ in 0..<10 { scores = try runPage() }
        var timings: [Double] = []
        for _ in 0..<100 {
          timings.append(try milliseconds { scores = try runPage() })
        }
        precondition(scores.count == count && scores.allSatisfy { $0.isFinite && (0...1).contains($0) })
        results.append([
          "comments": count,
          "profile": profile,
          "first_ms": first,
          "p50_ms": percentile(timings, 0.5),
          "p95_ms": percentile(timings, 0.95),
          "min_ms": timings.min()!,
          "max_ms": timings.max()!
        ])
      }
    }
    let data = try JSONSerialization.data(withJSONObject: [
      "runtime": "ONNX Runtime 1.19.2 CPU single-thread",
      "scope": "Production Swift tokenizer/scorer/ObjC++ session, no Flutter or iPhone",
      "repetitions": 100,
      "warmup": 10,
      "session_init_ms": initialization,
      "peak_rss_before_init_bytes": rssBefore,
      "peak_rss_after_bench_bytes": peakRSS(),
      "maximum_scalar_batch_score_difference": maxDifference,
      "fixture_count": fixtureCount,
      "fixture_maximum_scalar_batch_difference": fixtureMaxDifference,
      "fixture_threshold_0_5_disagreements": thresholdDisagreements,
      "sample_scalar_scores": scalar,
      "sample_batch_scores": batch,
      "results": results
    ], options: [.prettyPrinted, .sortedKeys])
    print(String(decoding: data, as: UTF8.self))
  }
}
