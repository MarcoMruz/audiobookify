import Foundation

/// What the phone has read of one request folder; all nil once the folder is gone.
public struct HandOffSnapshot: Equatable, Sendable {
    public var request: HandOffRequest?
    public var claim: HandOffClaim?
    public var failure: HandOffFailure?
    public static let gone = HandOffSnapshot(request: nil, claim: nil, failure: nil)

    public init(request: HandOffRequest?, claim: HandOffClaim?, failure: HandOffFailure?) {
        (self.request, self.claim, self.failure) = (request, claim, failure)
    }
}

public enum HandOffStatus: Equatable, Sendable {
    /// Not claimed yet.
    case sent
    case making(fraction: Double?)
    /// The Mac removed the folder; the finished book has not reached this phone's listing yet.
    case finishing
    case done
    case failed(message: String, suggestion: String)
    /// The Mac is gone: the phone makes the book itself.
    case takeBack
}

extension HandOff {
    /// `lastHeard` is when the phone sent the request, last saw a fresh claim, or came back to
    /// looking: a copy of claim.json read just after a long sleep is old until iCloud delivers the new one.
    public static func status(_ snapshot: HandOffSnapshot, bookListed: Bool, lastHeard: Date, macThere: Bool,
                              now: Date) -> HandOffStatus {
        if bookListed { return .done }
        if let failure = snapshot.failure { return .failed(message: failure.message, suggestion: failure.suggestion) }
        let waited = { (since: Double) in now.timeIntervalSince1970 - max(since, lastHeard.timeIntervalSince1970) >= patience }
        if let claim = snapshot.claim { return waited(claim.updatedAt) ? .takeBack : .making(fraction: claim.fraction) }
        if let request = snapshot.request { return waited(request.requestedAt) ? .takeBack : .sent }
        // The Mac removed the request; its book may take a while to upload. Only a Mac that went away loses it.
        return waited(lastHeard.timeIntervalSince1970) && !macThere ? .takeBack : .finishing
    }

    public static func lastHeard(_ previous: Date, _ snapshot: HandOffSnapshot) -> Date {
        max(previous, snapshot.claim.map { Date(timeIntervalSince1970: $0.updatedAt) } ?? previous)
    }
}

/// What the Mac needs to know about a request folder to decide whether to take it.
public struct RequestFolderFacts: Equatable, Sendable {
    public let hasRequest: Bool
    public let hasFailure: Bool
    public init(hasRequest: Bool, hasFailure: Bool) { (self.hasRequest, self.hasFailure) = (hasRequest, hasFailure) }
}

/// The Mac's side: which requests to take, and which it took that are gone.
public enum MacTake {
    /// An old claim.json from an earlier run does not count: only `taken`, this run's, does.
    public static func toClaim(_ folders: [String: RequestFolderFacts], taken: Set<String>) -> [String] {
        folders.filter { $0.value.hasRequest && !$0.value.hasFailure && !taken.contains($0.key) }.keys.sorted()
    }

    public static func gone(_ taken: Set<String>, present: Set<String>) -> Set<String> { taken.subtracting(present) }
}
