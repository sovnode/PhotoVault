import Foundation
import Accelerate

/// A tag a classifier found, with its score (0–1).
public struct ScoredTag: Sendable, Equatable {
    public var name: String
    public var score: Double

    public init(name: String, score: Double) {
        self.name = name
        self.score = score
    }
}

/// Something that tags photos from their thumbnails: SigLIP 2, or in the
/// tests a stand-in.
public protocol TagClassifier: Sendable {
    /// Its record for each photo, without the date: each photo's record
    /// carries the time that photo was tagged.
    var record: ToolRecord { get }
    /// How many photos it can usefully work on at once when told to hurry.
    var parallelism: Int { get }
    /// The tags above its threshold, most confident first, in display form.
    /// `fast` runs it at a higher priority.
    func classify(thumbnail: Data, fast: Bool) async throws -> [ScoredTag]
}

/// How hard a tagging run works, changeable while it runs (Tag faster).
public final class TaggingPace: @unchecked Sendable {
    private let lock = NSLock()
    private var _fast = false
    public init() {}
    public var isFast: Bool {
        get { lock.withLock { _fast } }
        set { lock.withLock { _fast = newValue } }
    }
}
