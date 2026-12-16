// Swift port of OjinjinNet v1.4.0 WordPieceTokenizer.
// Copyright 2026 LiJiaHua1024. Licensed under Apache-2.0.
// Modified for Swift Foundation. See OjinjinNanoAssets/LICENSE and NOTICE.

import Foundation

final class OjinjinNanoTokenizer {
    private let vocabulary: [String: Int64]
    private let unknownID: Int64
    private let classID: Int64
    private let separatorID: Int64
    let padID: Int64

    init(vocabURL: URL) throws {
        let contents = try String(contentsOf: vocabURL, encoding: .utf8)
        var lines = contents.components(separatedBy: "\n")
        if lines.last == "" {
            lines.removeLast()
        }
        var vocabulary: [String: Int64] = [:]
        for (index, line) in lines.enumerated() {
            let token = line.hasSuffix("\r") ? String(line.dropLast()) : line
            vocabulary[token] = Int64(index)
        }
        self.vocabulary = vocabulary
        unknownID = vocabulary["[UNK]"] ?? 100
        classID = vocabulary["[CLS]"] ?? 101
        separatorID = vocabulary["[SEP]"] ?? 102
        padID = vocabulary["[PAD]"] ?? 0
    }

    func encode(_ text: String) -> [Int64] {
        var ids: [Int64] = []
        var raw = String.UnicodeScalarView()

        func flushRaw() {
            guard !raw.isEmpty else { return }
            ids.append(contentsOf: tokenizeRaw(String(raw)))
            raw.removeAll(keepingCapacity: true)
        }

        for scalar in text.unicodeScalars {
            if scalar.value == 0 || scalar.value == 0xFFFD || isControl(scalar) {
                continue
            }
            if isWhitespace(scalar) {
                flushRaw()
            } else if isChinese(scalar.value) {
                flushRaw()
                ids.append(vocabulary[String(scalar)] ?? unknownID)
            } else {
                raw.append(scalar)
            }
        }
        flushRaw()

        if ids.count > 190 {
            ids = Array(ids.prefix(140)) + Array(ids.suffix(50))
        }
        return [classID] + ids + [separatorID]
    }

    private func tokenizeRaw(_ text: String) -> [Int64] {
        let normalized = text.lowercased().decomposedStringWithCanonicalMapping
        var ids: [Int64] = []
        var word: [Unicode.Scalar] = []

        func flushWord() {
            guard !word.isEmpty else { return }
            ids.append(contentsOf: wordpiece(word))
            word.removeAll(keepingCapacity: true)
        }

        for scalar in normalized.unicodeScalars {
            if scalar.properties.generalCategory == .nonspacingMark {
                continue
            }
            if isPunctuation(scalar) {
                flushWord()
                ids.append(contentsOf: wordpiece([scalar]))
            } else {
                word.append(scalar)
            }
        }
        flushWord()
        return ids
    }

    private func wordpiece(_ scalars: [Unicode.Scalar]) -> [Int64] {
        guard scalars.count <= 100 else { return [unknownID] }
        var ids: [Int64] = []
        var start = 0
        while start < scalars.count {
            var end = scalars.count
            var match: Int64?
            while start < end {
                let body = String(String.UnicodeScalarView(scalars[start..<end]))
                let candidate = start == 0 ? body : "##" + body
                if let id = vocabulary[candidate] {
                    match = id
                    break
                }
                end -= 1
            }
            guard let match else { return [unknownID] }
            ids.append(match)
            start = end
        }
        return ids
    }

    private func isWhitespace(_ scalar: Unicode.Scalar) -> Bool {
        scalar == " " || scalar == "\t" || scalar == "\n" || scalar == "\r"
            || scalar.properties.generalCategory == .spaceSeparator
    }

    private func isControl(_ scalar: Unicode.Scalar) -> Bool {
        if scalar == "\t" || scalar == "\n" || scalar == "\r" {
            return false
        }
        return scalar.properties.generalCategory == .control
            || scalar.properties.generalCategory == .format
    }

    private func isPunctuation(_ scalar: Unicode.Scalar) -> Bool {
        let value = scalar.value
        if (33...47).contains(value) || (58...64).contains(value)
            || (91...96).contains(value) || (123...126).contains(value) {
            return true
        }
        switch scalar.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation,
             .closePunctuation, .initialPunctuation, .finalPunctuation,
             .otherPunctuation:
            return true
        default:
            return false
        }
    }

    private func isChinese(_ value: UInt32) -> Bool {
        (0x4E00...0x9FFF).contains(value) || (0x3400...0x4DBF).contains(value)
            || (0x20000...0x2A6DF).contains(value) || (0x2A700...0x2B73F).contains(value)
            || (0x2B740...0x2B81F).contains(value) || (0x2B820...0x2CEAF).contains(value)
            || (0xF900...0xFAFF).contains(value) || (0x2F800...0x2FA1F).contains(value)
    }
}
