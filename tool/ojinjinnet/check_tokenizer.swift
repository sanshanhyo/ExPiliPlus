import Foundation

private struct TokenizerFixture: Decodable {
    let text: String
    let ids: [Int64]
}

@main
struct CheckTokenizer {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else {
            throw NSError(domain: "CheckTokenizer", code: 1, userInfo: [NSLocalizedDescriptionKey: "Pass vocabulary and fixture JSON paths."])
        }
        let tokenizer = try OjinjinNanoTokenizer(vocabURL: URL(fileURLWithPath: CommandLine.arguments[1]))
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
        let fixtures = try JSONDecoder().decode([TokenizerFixture].self, from: data)
        for (index, fixture) in fixtures.enumerated() {
            guard tokenizer.encode(fixture.text) == fixture.ids else {
                throw NSError(domain: "CheckTokenizer", code: 2, userInfo: [NSLocalizedDescriptionKey: "Tokenizer mismatch in synthetic fixture \(index)."])
            }
        }
        print("Matched \(fixtures.count) synthetic Python-reference token sequences.")
    }
}
