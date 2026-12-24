import DrobuControl
import Foundation

/// Applies a `drobu` command to the app's own sleep services, so the menu bar,
/// the panel and the command always describe the same session.
@MainActor
final class RemoteControlHandler {
    private let keepAwake: CaffeinateService
    private let closedLidRemaining: () -> TimeInterval?
    private let isUsageBlocked: () -> Bool

    init(
        keepAwake: CaffeinateService,
        closedLidRemaining: @escaping () -> TimeInterval?,
        isUsageBlocked: @escaping () -> Bool
    ) {
        self.keepAwake = keepAwake
        self.closedLidRemaining = closedLidRemaining
        self.isUsageBlocked = isUsageBlocked
    }

    /// Wire-level entry point. Anything undecodable is refused, never fatal.
    func respond(to data: Data) -> Data {
        let reply: ControlReply
        if let request = try? JSONDecoder().decode(ControlRequest.self, from: data) {
            reply = handle(request)
            Log.info("RemoteControl: \(Self.name(of: request)) → \(reply.outcome.rawValue)")
        } else {
            reply = ControlReply(.unsupported)
            Log.error("RemoteControl: undecodable request")
        }
        return (try? JSONEncoder().encode(reply)) ?? Data()
    }

    func handle(_ request: ControlRequest) -> ControlReply {
        switch request {
        case .status:
            return reply(.status)
        case .stop:
            // Closed Lid is reported, never controlled: starting it needs Touch ID.
            guard closedLidEnd == nil, keepAwakeEnd != nil else { return reply(.nothingToStop) }
            keepAwake.stop()
            return reply(.stopped)
        case .awake(let deadline):
            return awake(until: deadline)
        case .extend(let interval):
            guard !isUsageBlocked() else { return reply(.usageBlocked) }
            guard closedLidEnd == nil else { return reply(.closedLidOn) }
            guard let end = keepAwakeEnd else { return reply(.nothingToExtend) }
            guard interval > 0, interval <= ControlChannel.maximumDuration else { return reply(.invalidTime) }
            keepAwake.extend(by: interval)
            return reply(reaches(end.addingTimeInterval(interval)) ? .extended : .failed)
        }
    }

    // MARK: - Private

    private func awake(until deadline: Date) -> ControlReply {
        guard !isUsageBlocked() else { return reply(.usageBlocked) }
        let duration = deadline.timeIntervalSinceNow
        guard duration > 0, duration <= ControlChannel.maximumLeadTime else { return reply(.invalidTime) }
        if let closedLidEnd {
            return reply(closedLidEnd >= deadline ? .alreadyAwake : .closedLidOn)
        }
        guard !reaches(deadline) else { return reply(.alreadyAwake) }
        keepAwake.start(duration: duration)
        return reply(reaches(deadline) ? .started : .failed)
    }

    /// Whether Keep Awake lasts until `deadline`, give or take a second of
    /// rounding between when a session is timed and when it is read back.
    private func reaches(_ deadline: Date) -> Bool {
        guard let keepAwakeEnd else { return false }
        return keepAwakeEnd >= deadline.addingTimeInterval(-1)
    }

    private var keepAwakeEnd: Date? { Self.end(after: keepAwake.isActive ? keepAwake.remainingTime : nil) }
    private var closedLidEnd: Date? { Self.end(after: closedLidRemaining()) }

    private static func end(after remaining: TimeInterval?) -> Date? {
        guard let remaining, remaining > 0 else { return nil }
        return Date().addingTimeInterval(remaining)
    }

    private func reply(_ outcome: ControlReply.Outcome) -> ControlReply {
        ControlReply(outcome, keepAwakeEnd: keepAwakeEnd, closedLidEnd: closedLidEnd)
    }

    private static func name(of request: ControlRequest) -> String {
        switch request {
        case .awake: return "awake"
        case .extend: return "extend"
        case .stop: return "stop"
        case .status: return "status"
        }
    }
}
