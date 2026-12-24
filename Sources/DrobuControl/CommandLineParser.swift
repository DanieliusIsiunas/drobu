import Foundation

public enum ParsedCommand: Equatable, Sendable {
    case send(ControlRequest)
    case help
}

public struct CommandLineFailure: Error, Equatable {
    public let message: String
    public let exitCode: ControlExitCode
}

public enum CommandLineParser {
    public static let usage = """
        Control Keep Awake in the running Drobu app.

          drobu awake <duration>              Stay awake at least this long: 90m, 2h, 1h30m
          drobu awake --until <HH:MM>         Stay awake at least until this time today
          drobu awake --until tomorrow <HH:MM>
          drobu extend <duration>             Add time to a running session
          drobu stop                          End Keep Awake
          drobu status                        Show what is on and until when

        `awake` never shortens a session. In anything that repeats, use --until: a duration
        counts from each call.
        Exit codes: 0 done, 1 refused, 2 usage mistake, 3 Drobu not reachable.
        """

    public static func parse(
        _ arguments: [String],
        now: Date = Date(),
        calendar: Calendar = .current
    ) throws -> ParsedCommand {
        guard let command = arguments.first else { return .help }
        let rest = Array(arguments.dropFirst())

        switch command {
        case "help", "--help", "-h":
            return .help
        case "awake":
            if rest.first == "--until" {
                let deadline = try deadline(from: rest.dropFirst().joined(separator: " "), now: now, calendar: calendar)
                return .send(.awake(until: deadline))
            }
            return .send(.awake(until: now.addingTimeInterval(try onlyDuration(in: rest, of: command))))
        case "extend":
            return .send(.extend(by: try onlyDuration(in: rest, of: command)))
        case "stop", "status":
            guard rest.isEmpty else { throw usageMistake("`drobu \(command)` takes no arguments.") }
            return .send(command == "stop" ? .stop : .status)
        default:
            throw usageMistake("Unknown command `\(command)`. Run `drobu help` for the list.")
        }
    }

    // MARK: - Private

    private static func onlyDuration(in arguments: [String], of command: String) throws -> TimeInterval {
        guard arguments.count == 1, let seconds = duration(from: arguments[0]) else {
            throw usageMistake("`drobu \(command)` needs one duration of up to 48h, such as 90m, 2h or 1h30m.")
        }
        return seconds
    }

    private static func duration(from text: String) -> TimeInterval? {
        guard let match = text.wholeMatch(of: /(?:(\d{1,4})h)?(?:(\d{1,4})m)?/) else { return nil }
        let hours = match.1.flatMap { Double($0) } ?? 0
        let minutes = match.2.flatMap { Double($0) } ?? 0
        let seconds = hours * 3600 + minutes * 60
        return seconds > 0 && seconds <= ControlChannel.maximumDuration ? seconds : nil
    }

    private static func deadline(from text: String, now: Date, calendar: Calendar) throws -> Date {
        guard let match = text.wholeMatch(of: /(tomorrow )?(\d{1,2}):(\d{2})/),
              let hour = Int(match.2), hour < 24,
              let minute = Int(match.3), minute < 60,
              let day = calendar.date(byAdding: .day, value: match.1 == nil ? 0 : 1, to: calendar.startOfDay(for: now)),
              let deadline = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
        else {
            throw usageMistake("`--until` needs a 24-hour time, such as 18:00 or tomorrow 07:30.")
        }
        guard deadline > now else {
            throw CommandLineFailure(
                message: "\(text) has already passed today, so nothing was started. For the next day, use: --until tomorrow \(text)",
                exitCode: .refused)
        }
        return deadline
    }

    private static func usageMistake(_ message: String) -> CommandLineFailure {
        CommandLineFailure(message: message, exitCode: .usage)
    }
}
