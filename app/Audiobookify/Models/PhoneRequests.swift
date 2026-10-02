import AudiobookifyKit
import Foundation

/// Books the iPhone handed over: claimed, made by the converter under the phone's id,
/// and reported back through the request folder (spec: make-on-mac § 4).
@MainActor
final class PhoneRequests {
    typealias Submit = (_ id: String, _ book: URL, _ request: HandOffRequest) -> Void

    private struct Taken { var fraction: Double?; var submitted = false }

    private let library: URL
    private let staging: URL
    private let watcher: RequestWatching
    private let submit: Submit
    private let cancel: (String) -> Void
    private let now: () -> Date
    /// Claimed by this run of the app; an older claim.json does not count.
    private var taken: [String: Taken] = [:]
    /// Let go this run: never claimed again, so their claims go stale and the phone takes them back.
    private var dropped: Set<String> = []
    private var timer: Timer?

    init(library: URL, staging: URL, watcher: RequestWatching, submit: @escaping Submit,
         cancel: @escaping (String) -> Void, now: @escaping () -> Date = Date.init) {
        (self.library, self.staging, self.watcher) = (library, staging, watcher)
        (self.submit, self.cancel, self.now) = (submit, cancel, now)
    }

    func start() {
        watcher.onChange = { [weak self] in self?.changed() }
        watcher.start()
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.renewClaims() }
        }
    }

    func isFromPhone(_ id: String) -> Bool { taken[id] != nil }

    func progress(_ id: String, fraction: Double) {
        guard taken[id] != nil else { return }
        taken[id]?.fraction = fraction
    }

    func finished(_ id: String) {
        guard taken.removeValue(forKey: id) != nil else { return }
        HandOff.remove(folder(id))
        removeCopy(id)
    }

    func failed(_ id: String, message: String, suggestion: String) {
        guard taken.removeValue(forKey: id) != nil else { return }
        try? HandOff.write(HandOffFailure(message: message, suggestion: suggestion), named: HandOff.failedFile, in: folder(id))
        removeCopy(id)
    }

    /// She stopped it on the Mac: the phone shows it stopped, and does not make it itself.
    func stoppedHere(_ id: String) {
        failed(id, message: Wording.stoppedOnMac, suggestion: Wording.stoppedOnMacSuggestion)
    }

    /// The converter could not take it: the phone makes it, though this Mac is still there.
    func letGo(_ id: String) {
        guard taken.removeValue(forKey: id) != nil else { return }
        dropped.insert(id)
        try? HandOff.write(HandOffReturn(at: now().timeIntervalSince1970), named: HandOff.returnedFile, in: folder(id))
        removeCopy(id)
    }

    func letGoAll() { taken.keys.forEach(letGo) }

    func renewClaims() {
        taken.forEach { id, job in writeClaim(id, fraction: job.fraction) }
    }

    private func changed() {
        let folders = watcher.folders
        // The phone took it back by removing the folder; iCloud may remove the files and leave
        // the folder, with this Mac's claim in it, behind.
        let asked = Set(folders.values.filter { $0.present.contains(HandOff.requestFile) }.map(\.id))
        MacTake.gone(Set(taken.keys), present: asked).forEach { id in
            taken[id] = nil
            removeCopy(id)
            cancel(id)
            HandOff.remove(folder(id))
        }
        MacTake.toClaim(folders.mapValues(\.facts), taken: Set(taken.keys).union(dropped)).forEach(claim)
        folders.values.filter { taken[$0.id]?.submitted == false }.forEach(submitIfHere)
    }

    /// Claimed before the book is here, so a slow upload does not look like a missing Mac.
    private func claim(_ id: String) {
        guard writeClaim(id, fraction: nil), FileManager.default.fileExists(atPath: folder(id).path) else { return }
        taken[id] = Taken()
    }

    private func submitIfHere(_ request: RequestFolder) {
        guard let asked = HandOff.read(HandOffRequest.self, named: HandOff.requestFile, in: request.url),
              request.downloaded.contains(asked.file.precomposedStringWithCanonicalMapping) else { return }
        do {
            // The converter reads its own copy: the phone may remove the folder at any moment.
            let copyFolder = staging.appendingPathComponent(".phone/\(request.id)", isDirectory: true)
            try FileManager.default.createDirectory(at: copyFolder, withIntermediateDirectories: true)
            let copy = copyFolder.appendingPathComponent(asked.file)
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: request.url.appendingPathComponent(asked.file), to: copy)
            taken[request.id]?.submitted = true
            submit(request.id, copy, asked)
        } catch {
            failed(request.id, message: ConversionError.unexpected.message, suggestion: ConversionError.unexpected.suggestion)
        }
    }

    @discardableResult
    private func writeClaim(_ id: String, fraction: Double?) -> Bool {
        (try? HandOff.write(HandOffClaim(updatedAt: now().timeIntervalSince1970, fraction: fraction),
                            named: HandOff.claimFile, in: folder(id))) != nil
    }

    private func folder(_ id: String) -> URL { HandOff.folder(for: id, in: library) }

    private func removeCopy(_ id: String) {
        try? FileManager.default.removeItem(at: staging.appendingPathComponent(".phone/\(id)", isDirectory: true))
    }
}
