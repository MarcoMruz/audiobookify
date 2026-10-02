import Foundation

/// What the phone has read of one request folder; all nil once the folder is gone.
public struct HandOffSnapshot: Equatable, Sendable {
    public var request: HandOffRequest?
    public var claim: HandOffClaim?
    public var failure: HandOffFailure?
    public var returned: Bool
    public static let gone = HandOffSnapshot(request: nil, claim: nil, failure: nil)

    public init(request: HandOffRequest?, claim: HandOffClaim?, failure: HandOffFailure?, returned: Bool = false) {
        (self.request, self.claim, self.failure, self.returned) = (request, claim, failure, returned)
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
    /// While the Mac is there it makes the book, however slowly iCloud brings its news; the phone
    /// makes it only once the Mac is gone and has been quiet for `patience`, or gave the book back.
    /// `lastHeard` is when the phone sent the request, last saw a fresh claim, or came back to
    /// looking: a copy of claim.json read just after a long sleep is old until iCloud delivers the new one.
    public static func status(_ snapshot: HandOffSnapshot, bookListed: Bool, lastHeard: Date, macThere: Bool,
                              now: Date) -> HandOffStatus {
        if bookListed { return .done }
        if let failure = snapshot.failure { return .failed(message: failure.message, suggestion: failure.suggestion) }
        if snapshot.returned { return .takeBack }
        let gone = { (since: Double) in
            !macThere && now.timeIntervalSince1970 - max(since, lastHeard.timeIntervalSince1970) >= patience
        }
        if let claim = snapshot.claim { return gone(claim.updatedAt) ? .takeBack : .making(fraction: claim.fraction) }
        if let request = snapshot.request { return gone(request.requestedAt) ? .takeBack : .sent }
        return gone(lastHeard.timeIntervalSince1970) ? .takeBack : .finishing
    }

    public static func lastHeard(_ previous: Date, _ snapshot: HandOffSnapshot) -> Date {
        max(previous, snapshot.claim.map { Date(timeIntervalSince1970: $0.updatedAt) } ?? previous)
    }
}

/// What the Mac needs to know about a request folder to decide whether to take it.
public struct RequestFolderFacts: Equatable, Sendable {
    public let hasRequest: Bool
    public let hasFailure: Bool
    public let hasReturn: Bool
    public init(hasRequest: Bool, hasFailure: Bool, hasReturn: Bool = false) {
        (self.hasRequest, self.hasFailure, self.hasReturn) = (hasRequest, hasFailure, hasReturn)
    }
}

/// The Mac's side: which requests to take, and which it took that are gone.
public enum MacTake {
    /// An old claim.json from an earlier run does not count: only `taken`, this run's, does.
    public static func toClaim(_ folders: [String: RequestFolderFacts], taken: Set<String>) -> [String] {
        folders.filter { $0.value.hasRequest && !$0.value.hasFailure && !$0.value.hasReturn && !taken.contains($0.key) }
            .keys.sorted()
    }

    public static func gone(_ taken: Set<String>, present: Set<String>) -> Set<String> { taken.subtracting(present) }
}
