import Foundation

/// Turns a reply into the one sentence the command prints.
public enum ReplyFormatter {
    public static func sentence(
        for reply: ControlReply,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let closedLid = reply.closedLidEnd.map { "Closed Lid is on until \(time($0, now: now, calendar: calendar))" }
        let keepAwake = reply.keepAwakeEnd.map { "Keep Awake is on until \(time($0, now: now, calendar: calendar))" }
        let state = closedLid ?? keepAwake ?? "Keep Awake is off"

        switch reply.outcome {
        case .started, .extended, .status:
            return "\(state)."
        case .alreadyAwake:
            return "\(state) already, so nothing changed."
        case .stopped:
            return "Keep Awake is off."
        case .nothingToStop:
            return closedLid.map { "\($0). This command doesn't stop it; use Drobu's menu." } ?? "Keep Awake was already off."
        case .nothingToExtend:
            return "Keep Awake is off, so there is nothing to extend. Start it with `drobu awake`."
        case .closedLidOn:
            return "\(state). This command doesn't change it, so nothing was done."
        case .usageBlocked:
            return "Drobu's trial or license needs attention, so nothing was done. Open Drobu to sort it out."
        case .invalidTime:
            return "That time is in the past or more than 48 hours away, so nothing was done."
        case .failed:
            return "macOS refused to keep the Mac awake. \(state)."
        case .unsupported:
            return "The running Drobu doesn't understand this command. Quit and reopen Drobu, then try again."
        }
    }

    public static func exitCode(for outcome: ControlReply.Outcome) -> ControlExitCode {
        switch outcome {
        case .started, .alreadyAwake, .extended, .stopped, .nothingToStop, .status:
            return .success
        case .nothingToExtend, .closedLidOn, .usageBlocked, .invalidTime, .failed, .unsupported:
            return .refused
        }
    }

    /// 24-hour, matching what `--until` accepts. Rounded to the nearest second so
    /// float error can't turn 18:00 into 17:59.
    private static func time(_ date: Date, now: Date, calendar: Calendar) -> String {
        let date = Date(timeIntervalSinceReferenceDate: date.timeIntervalSinceReferenceDate.rounded())
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        let days = calendar.dateComponents(
            [.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date)).day ?? 0
        switch days {
        case 0: formatter.dateFormat = "HH:mm"
        case 1: formatter.dateFormat = "'tomorrow' HH:mm"
        default: formatter.dateFormat = "EEE d MMM HH:mm"
        }
        return formatter.string(from: date)
    }
}
