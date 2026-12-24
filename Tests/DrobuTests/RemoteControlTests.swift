import DrobuControl
import Foundation
import os
import Testing
@testable import DrobuCore

@MainActor
@Suite("Remote control")
struct RemoteControlTests {
    /// A handler over a real session state machine and a fake power assertion.
    @MainActor
    private final class Fixture {
        let assertion = FakePowerAssertion()
        let keepAwake: CaffeinateService
        var closedLidRemaining: TimeInterval?
        var isUsageBlocked = false
        private(set) lazy var handler = RemoteControlHandler(
            keepAwake: keepAwake,
            closedLidRemaining: { [unowned self] in closedLidRemaining },
            isUsageBlocked: { [unowned self] in isUsageBlocked })

        init() { keepAwake = CaffeinateService(assertion: assertion) }
    }

    private func near(_ date: Date?, _ expected: Date) -> Bool {
        date.map { abs($0.timeIntervalSince(expected)) < 1 } ?? false
    }

    @Test func repeatingTheSameDeadlineKeepsOneSession() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        let deadline = Date().addingTimeInterval(9 * 3600)

        #expect(fixture.handler.handle(.awake(until: deadline)).outcome == .started)
        for _ in 0..<3 {
            let reply = fixture.handler.handle(.awake(until: deadline))
            #expect(reply.outcome == .alreadyAwake)
            #expect(near(reply.keepAwakeEnd, deadline))
        }
        #expect(fixture.assertion.holdCount == 1)
    }

    @Test func aLongerSessionIsNotShortened() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        fixture.keepAwake.start(duration: 12 * 3600)

        let reply = fixture.handler.handle(.awake(until: Date().addingTimeInterval(9 * 3600)))
        #expect(reply.outcome == .alreadyAwake)
        #expect(near(reply.keepAwakeEnd, Date().addingTimeInterval(12 * 3600)))
    }

    @Test func aShorterSessionIsLengthened() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        fixture.keepAwake.start(duration: 3600)
        let deadline = Date().addingTimeInterval(9 * 3600)

        let reply = fixture.handler.handle(.awake(until: deadline))
        #expect(reply.outcome == .started)
        #expect(near(reply.keepAwakeEnd, deadline))
    }

    @Test func awakeStartsAgainAfterAStop() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        let deadline = Date().addingTimeInterval(3600)
        _ = fixture.handler.handle(.awake(until: deadline))

        #expect(fixture.handler.handle(.stop) == ControlReply(.stopped))
        #expect(!fixture.keepAwake.isActive)
        #expect(fixture.handler.handle(.stop).outcome == .nothingToStop)
        #expect(fixture.handler.handle(.awake(until: deadline)).outcome == .started)
    }

    @Test func extendAddsTimeOnlyToARunningSession() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        #expect(fixture.handler.handle(.extend(by: 3600)).outcome == .nothingToExtend)
        #expect(!fixture.keepAwake.isActive)

        fixture.keepAwake.start(duration: 3600)
        let reply = fixture.handler.handle(.extend(by: 7200))
        #expect(reply.outcome == .extended)
        #expect(near(reply.keepAwakeEnd, Date().addingTimeInterval(3 * 3600)))
    }

    @Test func closedLidIsReportedAndNeverChanged() {
        let fixture = Fixture()
        fixture.closedLidRemaining = 6 * 3600

        #expect(fixture.handler.handle(.awake(until: Date().addingTimeInterval(5 * 3600))).outcome == .alreadyAwake)
        let tooShort = fixture.handler.handle(.awake(until: Date().addingTimeInterval(9 * 3600)))
        #expect(tooShort.outcome == .closedLidOn)
        #expect(near(tooShort.closedLidEnd, Date().addingTimeInterval(6 * 3600)))
        #expect(fixture.handler.handle(.extend(by: 3600)).outcome == .closedLidOn)
        #expect(fixture.assertion.holdCount == 0)
    }

    @Test func stopChangesNothingWhileClosedLidIsOn() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        fixture.keepAwake.start(duration: 3600)
        fixture.closedLidRemaining = 6 * 3600

        #expect(fixture.handler.handle(.stop).outcome == .nothingToStop)
        #expect(fixture.keepAwake.isActive)
    }

    @Test func anExpiredClosedLidSessionDoesNotBlock() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        fixture.closedLidRemaining = 0
        #expect(fixture.handler.handle(.awake(until: Date().addingTimeInterval(3600))).outcome == .started)
    }

    @Test func aBlockedLicenseStillAllowsStopAndStatus() {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        fixture.keepAwake.start(duration: 3600)
        fixture.isUsageBlocked = true

        #expect(fixture.handler.handle(.awake(until: Date().addingTimeInterval(7200))).outcome == .usageBlocked)
        #expect(fixture.handler.handle(.extend(by: 3600)).outcome == .usageBlocked)
        #expect(fixture.handler.handle(.status).keepAwakeEnd != nil)
        #expect(fixture.handler.handle(.stop).outcome == .stopped)
    }

    @Test func aRefusedPowerAssertionIsAFailure() {
        let fixture = Fixture()
        fixture.assertion.shouldSucceed = false
        #expect(fixture.handler.handle(.awake(until: Date().addingTimeInterval(3600))) == ControlReply(.failed))
    }

    @Test func aRefusedExtensionIsAFailure() {
        let fixture = Fixture()
        fixture.keepAwake.start(duration: 3600)
        fixture.assertion.shouldSucceed = false
        #expect(fixture.handler.handle(.extend(by: 3600)) == ControlReply(.failed))
    }

    @Test(arguments: [-60, 50 * 3600] as [TimeInterval])
    func deadlinesOutsideTheLimitAreRefused(offset: TimeInterval) {
        let fixture = Fixture()
        #expect(fixture.handler.handle(.awake(until: Date().addingTimeInterval(offset))).outcome == .invalidTime)
        #expect(!fixture.keepAwake.isActive)
    }

    // MARK: - Over a real port

    private func uniquePortName() -> String { "com.danielius.drobu-tests.\(UUID().uuidString)" }

    @Test func aRequestGetsItsReplyOverTheRealPort() throws {
        let fixture = Fixture()
        defer { fixture.keepAwake.cleanup() }
        let name = uniquePortName()
        let server = RemoteControlServer(portName: name) { fixture.handler.respond(to: $0) }
        #expect(server != nil)

        let deadline = Date().addingTimeInterval(3600)
        let reply = try ControlClient.send(.awake(until: deadline), portName: name)
        #expect(reply.outcome == .started)
        #expect(near(reply.keepAwakeEnd, deadline))
        #expect(fixture.keepAwake.isActive)
    }

    /// An open menu or alert runs the main run loop in another common mode.
    @Test func requestsAreAnsweredInEveryCommonRunLoopMode() {
        let mode = CFRunLoopMode("drobu-tests-common-mode" as CFString)
        CFRunLoopAddCommonMode(CFRunLoopGetMain(), mode)
        let name = uniquePortName()
        let server = RemoteControlServer(portName: name) { _ in
            (try? JSONEncoder().encode(ControlReply(.status))) ?? Data()
        }
        #expect(server != nil)

        let answer = OSAllocatedUnfairLock<ControlReply?>(initialState: nil)
        Thread.detachNewThread {
            let reply = try? ControlClient.send(.status, portName: name, timeout: 2)
            answer.withLock { $0 = reply }
        }
        let giveUp = Date().addingTimeInterval(3)
        while Date() < giveUp, answer.withLock({ $0 }) == nil { CFRunLoopRunInMode(mode, 0.05, true) }
        #expect(answer.withLock { $0 } == ControlReply(.status))
    }

    @Test func aMissingAppIsReported() {
        #expect(throws: ControlClient.Failure.noPort) {
            try ControlClient.send(.status, portName: uniquePortName())
        }
    }

    @Test func aTakenNameIsRefused() {
        let name = uniquePortName()
        let first = RemoteControlServer(portName: name) { $0 }
        #expect(first != nil)
        #expect(RemoteControlServer(portName: name) { $0 } == nil)
    }

    @Test func undecodableDataIsRefused() throws {
        let data = Fixture().handler.respond(to: Data("not json".utf8))
        #expect(try JSONDecoder().decode(ControlReply.self, from: data).outcome == .unsupported)
    }
}
