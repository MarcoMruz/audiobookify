import CEspeakBridge
import Foundation

enum PhonemizerError: Error { case initialiseFailed, voiceNotFound(String) }

/// Text to phonemes, sentence by sentence, exactly as Piper's Python does it
/// (piper/phonemize_espeak.py). An actor because espeak-ng's state is global:
/// one voice at a time, one call at a time.
actor Phonemizer {
    private static let languageSwitch = try! NSRegularExpression(pattern: #"\([^)]+\)"#)

    init(dataDirectory: URL) throws {
        let short = FileManager.default.temporaryDirectory.appendingPathComponent("abk")
        let data = try EspeakData.resolve(bundled: dataDirectory, shortRoot: short)
        // espeak-ng wants the folder that contains `espeak-ng-data`.
        guard abk_initialize(data.deletingLastPathComponent().path) == 0 else {
            throw PhonemizerError.initialiseFailed
        }
    }

    func phonemize(_ text: String, voice: String) throws -> [[String]] {
        guard abk_set_voice(voice) == 0 else { throw PhonemizerError.voiceNotFound(voice) }

        var sentences: [[String]] = []
        var sentence: [String] = []
        text.withCString { start in
            var cursor: UnsafePointer<CChar>? = start
            var terminator: CChar = 0
            var endOfSentence: Int32 = 0
            while let clause = abk_next_clause(&cursor, &terminator, &endOfSentence) {
                var phonemes = String(cString: clause)
                phonemes = Self.languageSwitch.stringByReplacingMatches(
                    in: phonemes, range: NSRange(phonemes.startIndex..., in: phonemes),
                    withTemplate: "")
                if terminator != 0 {
                    let mark = String(UnicodeScalar(UInt8(bitPattern: terminator)))
                    phonemes += mark
                    // A comma, colon or semicolon is not a sentence boundary.
                    if [",", ":", ";"].contains(mark) { phonemes += " " }
                }
                // Python's list(NFD(s)) splits into code points, accents included.
                sentence += phonemes.decomposedStringWithCanonicalMapping
                    .unicodeScalars.map { String($0) }
                if endOfSentence != 0 {
                    sentences.append(sentence)
                    sentence = []
                }
            }
        }
        if !sentence.isEmpty { sentences.append(sentence) }
        // Piper drops a trailing empty sentence.
        if sentences.last?.isEmpty == true { sentences.removeLast() }
        return sentences
    }
}

extension Phonemizer {
    /// The espeak-ng data that ships inside the kit.
    static var bundledData: URL {
        Bundle.module.url(forResource: "espeak-ng-data", withExtension: nil)!
    }
}
