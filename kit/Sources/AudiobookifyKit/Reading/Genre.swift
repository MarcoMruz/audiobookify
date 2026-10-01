import Foundation

/// Which shelf a book goes on, from the subjects its publisher gave it (genre.py).
public enum Genre {
    // "Fiction / Fantasy / Epic" and "History -- Europe" are paths; the broad first part is the shelf.
    private static let path = PyRegex("\\s*(?:/|--|;|>|›)\\s*")
    // BISAC ("FIC009000") and Dewey ("823.914") are for catalogues, not for her.
    private static let code = PyRegex("^(?:[A-Z]{3}\\d{6}|[\\d.]+)$")

    public static func fromSubjects(_ subjects: [String]) -> String? {
        subjects.lazy.compactMap(shelf).first
    }

    private static func shelf(_ subject: String) -> String? {
        let name = PyText.strip(path.split(PyText.strip(subject)).first ?? "")
        guard !name.isEmpty, code.match(name) == nil else { return nil }
        // Shouted words read as words; short ones may be real abbreviations.
        let shouted = name == name.uppercased() && name != name.lowercased()
        return shouted && name.count > 3 ? name.prefix(1).uppercased() + name.dropFirst().lowercased() : name
    }
}
