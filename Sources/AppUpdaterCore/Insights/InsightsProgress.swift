import Foundation

/// How far an insights run is: per measurement, how many apps are done, and the app in flight.
public struct InsightsProgress: Sendable, Equatable {
    public let total: Int
    /// Apps whose bundle was read (size, signature and architectures from Info.plist / Mach-O).
    public let sized: Int
    /// Apps whose last launch date was read.
    public let launchDates: Int
    /// Apps fully analyzed, Gatekeeper verdict included.
    public let done: Int
    /// The longest-running app still being analyzed ("Now: Parallels Desktop").
    public let current: String?
    /// Increases with every report; reports can arrive out of order across tasks.
    public let sequence: Int

    public init(total: Int, sized: Int = 0, launchDates: Int = 0, done: Int = 0, current: String? = nil, sequence: Int = 0) {
        self.total = total
        self.sized = sized
        self.launchDates = launchDates
        self.done = done
        self.current = current
        self.sequence = sequence
    }

    /// `0...1` by finished apps.
    public var fraction: Double {
        total > 0 ? min(1, Double(done) / Double(total)) : 0
    }
}

/// Steps of one app's analysis, reported as they finish.
enum InsightsStage: Sendable {
    case started
    case sized
    case launchDate
    case finished
}

/// Counts stage reports from concurrent per-app tasks into one ordered `InsightsProgress`.
actor InsightsProgressTally {
    private let total: Int
    private let report: @Sendable (InsightsProgress) -> Void
    private var sized = 0
    private var launchDates = 0
    private var done = 0
    private var sequence = 0
    /// Names of apps being analyzed, oldest first.
    private var inFlight: [(id: String, name: String)] = []

    init(total: Int, report: @escaping @Sendable (InsightsProgress) -> Void) {
        self.total = total
        self.report = report
    }

    func record(_ stage: InsightsStage, for app: InstalledApp) {
        switch stage {
        case .started: inFlight.append((app.bundleIdentifier, app.name))
        case .sized: sized += 1
        case .launchDate: launchDates += 1
        case .finished:
            done += 1
            if let index = inFlight.firstIndex(where: { $0.id == app.bundleIdentifier }) { inFlight.remove(at: index) }
        }
        sequence += 1
        report(InsightsProgress(
            total: total, sized: sized, launchDates: launchDates, done: done,
            current: inFlight.first?.name, sequence: sequence
        ))
    }
}
