import CEspeakBridge
import Foundation

enum PhonemizerError: Error { case initialiseFailed, voiceNotFound(String) }

/// Text to phonemes, sentence by sentence, exactly as Piper's Python does it
/// (piper/phonemize_espeak.py).
///
/// There is one for the whole app, as Piper keeps one per process. espeak-ng's
/// state is global: initialising it a second time frees the tables a first
/// phonemizer is still reading. Being an actor makes the calls one at a time.
public actor Phonemizer {
    private static let languageSwitch = try! NSRegularExpression(pattern: #"\([^)]+\)"#)

    private static let instance = Result { try Phonemizer(dataDirectory: bundledData) }

    public static func shared() throws -> Phonemizer { try instance.get() }

    private init(dataDirectory: URL) throws {
        let data = try EspeakData.resolve(bundled: dataDirectory)
        // espeak-ng wants the folder that contains `espeak-ng-data`.
        guard abk_initialize(data.deletingLastPathComponent().path) == 0 else {
            throw PhonemizerError.initialiseFailed
        }
    }

    public func phonemize(_ text: String, voice: String) throws -> [[String]] {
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
    public static var bundledData: URL {
        Bundle.module.url(forResource: "espeak-ng-data", withExtension: nil)!
    }
}
