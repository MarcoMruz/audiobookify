/// Phonemes to model input, as piper/phoneme_ids.py does it: start, pad, then
/// each phoneme followed by a pad, then end. A phoneme the voice does not know
/// is skipped, as Piper skips it.
enum PhonemeIDs {
    static func ids(for phonemes: [String], map: [String: [Int]]) -> [Int] {
        let pad = map["_"] ?? []
        let body = phonemes.compactMap { map[$0] }.flatMap { $0 + pad }
        return (map["^"] ?? []) + pad + body + (map["$"] ?? [])
    }
}
