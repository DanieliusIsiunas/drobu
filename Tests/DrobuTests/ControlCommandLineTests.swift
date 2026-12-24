import Foundation
import Testing
@testable import DrobuControl

@Suite("Control command line")
struct ControlCommandLineTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Vilnius")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func parse(_ line: String, at now: Date) throws -> ParsedCommand {
        try CommandLineParser.parse(line.split(separator: " ").map(String.init), now: now, calendar: calendar)
    }

    @Test(arguments: [("90m", 5400.0), ("2h", 7200), ("1h30m", 5400), ("48h", 172_800)])
    func durationsParse(text: String, seconds: TimeInterval) throws {
        let now = date(24, 9)
        #expect(try parse("awake \(text)", at: now) == .send(.awake(until: now.addingTimeInterval(seconds))))
        #expect(try parse("extend \(text)", at: now) == .send(.extend(by: seconds)))
    }

    @Test func untilIsTheSameMomentHoweverOftenItIsAsked() throws {
        for hour in [9, 10, 17] {
            #expect(try parse("awake --until 18:00", at: date(24, hour)) == .send(.awake(until: date(24, 18))))
        }
    }

    @Test func untilTomorrowWorksAsOneOrTwoArguments() throws {
        let now = date(24, 22)
        let expected = ParsedCommand.send(.awake(until: date(25, 7, 30)))
        #expect(try parse("awake --until tomorrow 07:30", at: now) == expected)
        #expect(try CommandLineParser.parse(["awake", "--until", "tomorrow 07:30"], now: now, calendar: calendar) == expected)
    }

    /// 24 October 2026, the night before Vilnius clocks go back.
    @Test func tomorrowFitsTheLimitWhenTheClocksGoBack() throws {
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 24, hour: 0, minute: 30))!
        guard case .send(.awake(let deadline)) = try parse("awake --until tomorrow 23:45", at: now) else {
            Issue.record("expected an awake request")
            return
        }
        #expect(deadline.timeIntervalSince(now) > ControlChannel.maximumDuration)
        #expect(deadline.timeIntervalSince(now) <= ControlChannel.maximumLeadTime)
    }

    @Test(arguments: [18, 19])
    func aTimeThatHasPassedIsRefusedAndNamesTheTomorrowForm(hour: Int) {
        let failure = #expect(throws: CommandLineFailure.self) { try parse("awake --until 18:00", at: date(24, hour)) }
        #expect(failure?.exitCode == .refused)
        #expect(failure?.message.contains("--until tomorrow 18:00") == true)
    }

    @Test(arguments: [
        "awake", "awake 0m", "awake 10", "awake -1h", "awake 49h", "awake 2h 3h", "awake 99999999999h",
        "awake --until", "awake --until 25:00", "awake --until 18:60", "awake --until 6pm",
        "awake 2h --until 18:00", "awake --until 18:00 2h",
        "extend", "extend 0h", "stop now", "status --all", "sleep",
    ])
    func mistakesAreUsageErrors(line: String) {
        let failure = #expect(throws: CommandLineFailure.self) { try parse(line, at: date(24, 9)) }
        #expect(failure?.exitCode == .usage)
    }

    @Test func plainCommandsAndHelp() throws {
        let now = date(24, 9)
        #expect(try parse("stop", at: now) == .send(.stop))
        #expect(try parse("status", at: now) == .send(.status))
        #expect(try parse("", at: now) == .help)
        #expect(try parse("--help", at: now) == .help)
    }

    @Test func theAppIsFoundFromTheBundledCommandOnly() {
        #expect(ControlClient.appBundle(containing: URL(fileURLWithPath: "/Applications/Drobu.app/Contents/Helpers/drobu"))?.path
            == "/Applications/Drobu.app")
        #expect(ControlClient.appBundle(containing: URL(fileURLWithPath: "/repo/.build/release/DrobuCLI")) == nil)
    }

    @Test func aFailedProcessListingDoesNotMeanDrobuIsAbsent() {
        #expect(ControlClient.isAbsent(pgrepStatus: 1))
        for status: Int32 in [0, 2, 3] { #expect(!ControlClient.isAbsent(pgrepStatus: status)) }
    }

    // MARK: - Replies

    private func sentence(_ reply: ControlReply) -> String {
        ReplyFormatter.sentence(for: reply, now: date(24, 9), calendar: calendar)
    }

    @Test func repliesNameTheEndTime() {
        #expect(sentence(ControlReply(.started, keepAwakeEnd: date(24, 18))) == "Keep Awake is on until 18:00.")
        #expect(sentence(ControlReply(.alreadyAwake, keepAwakeEnd: date(24, 21)))
            == "Keep Awake is on until 21:00 already, so nothing changed.")
        #expect(sentence(ControlReply(.extended, keepAwakeEnd: date(25, 7, 30))) == "Keep Awake is on until tomorrow 07:30.")
        #expect(sentence(ControlReply(.status, keepAwakeEnd: date(26, 8))) == "Keep Awake is on until Sat 26 Dec 08:00.")
        #expect(sentence(ControlReply(.status)) == "Keep Awake is off.")
        #expect(sentence(ControlReply(.closedLidOn, closedLidEnd: date(24, 15))).hasPrefix("Closed Lid is on until 15:00."))
    }

    @Test(arguments: [ControlReply.Outcome.usageBlocked, .invalidTime, .failed])
    func refusalsStillSayWhatIsOn(outcome: ControlReply.Outcome) {
        #expect(sentence(ControlReply(outcome, keepAwakeEnd: date(24, 18))).hasSuffix("Keep Awake is on until 18:00."))
    }

    @Test func aFractionUnderTheMinuteDoesNotShowTheMinuteBefore() {
        #expect(sentence(ControlReply(.started, keepAwakeEnd: date(24, 18).addingTimeInterval(-0.01)))
            == "Keep Awake is on until 18:00.")
    }

    @Test func onlyRefusalsFail() {
        let refused = ControlReply.Outcome.allCases.filter { ReplyFormatter.exitCode(for: $0) == .refused }
        #expect(Set(refused) == [.nothingToExtend, .closedLidOn, .usageBlocked, .invalidTime, .failed, .unsupported])
    }
}
