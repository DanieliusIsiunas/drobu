import Foundation

/// Names and limits both ends of the control channel agree on.
public enum ControlChannel {
    public static let portName = "com.danielius.ClipboardHistory.control"

    /// Longest duration one request may name. Stops a mistyped one from holding
    /// the Mac awake for weeks.
    public static let maximumDuration: TimeInterval = 48 * 60 * 60

    /// Furthest deadline the app accepts. An hour over the longest duration,
    /// because `tomorrow 23:45` is up to 49 hours away when the clocks go back.
    public static let maximumLeadTime: TimeInterval = 49 * 60 * 60
}

/// What the `drobu` command asks the running app to do.
///
/// Any process in the login session can send one, so no case may ever return
/// clipboard content or history.
public enum ControlRequest: Codable, Equatable, Sendable {
    /// Keep the Mac awake at least until `until`. An absolute time, so repeating
    /// the same request never moves the end of the session.
    case awake(until: Date)
    case extend(by: TimeInterval)
    case stop
    case status
}

public struct ControlReply: Codable, Equatable, Sendable {
    public enum Outcome: String, Codable, Sendable, CaseIterable {
        case started
        case alreadyAwake
        case extended
        case stopped
        case nothingToStop
        case status
        // Refusals
        case nothingToExtend
        case closedLidOn
        case usageBlocked
        case invalidTime
        case failed
        case unsupported
    }

    public let outcome: Outcome
    /// End of each session after the request was handled; nil when that mode is off.
    public let keepAwakeEnd: Date?
    public let closedLidEnd: Date?

    public init(_ outcome: Outcome, keepAwakeEnd: Date? = nil, closedLidEnd: Date? = nil) {
        self.outcome = outcome
        self.keepAwakeEnd = keepAwakeEnd
        self.closedLidEnd = closedLidEnd
    }
}

public enum ControlExitCode: Int32, Sendable {
    case success = 0
    case refused = 1
    case usage = 2
    case unreachable = 3
}
