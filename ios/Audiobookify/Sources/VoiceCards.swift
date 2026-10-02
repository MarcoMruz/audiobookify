import AudiobookifyKit
import Foundation

/// What a voice's card says: what it sounds like, and this book's time when the Mac has measured it.
enum VoiceCards {
    static func lines(_ voice: ReadingVoice, characters: Int, macVoice: MacVoice?, now: Date, calendar: Calendar) -> [String] {
        let time = macVoice?.secondsPerCharacter.map { pace in
            Wording.thisBook(seconds: Double(characters) * pace, now: now, calendar: calendar)
        }
        return [voice.blurb] + [time].compactMap { $0 }
    }
}
