import CoreFoundation
import Foundation

public enum ControlClient {
    public enum Failure: Error, Equatable {
        /// No port to talk to: Drobu isn't running, is too old to have one, or this
        /// shell is sandboxed and may not look it up.
        case noPort
        /// The app owns the port but sent no usable reply in time.
        case noAnswer
    }

    public static func send(
        _ request: ControlRequest,
        portName: String = ControlChannel.portName,
        timeout: TimeInterval = 5
    ) throws -> ControlReply {
        guard let port = CFMessagePortCreateRemote(nil, portName as CFString) else { throw Failure.noPort }
        let payload = try JSONEncoder().encode(request)
        var response: Unmanaged<CFData>?
        let status = CFMessagePortSendRequest(
            port, 0, payload as CFData, timeout, timeout, CFRunLoopMode.defaultMode.rawValue, &response)
        guard status == kCFMessagePortSuccess,
              let data = response?.takeRetainedValue() as Data?,
              let reply = try? JSONDecoder().decode(ControlReply.self, from: data)
        else { throw Failure.noAnswer }
        return reply
    }

    /// True only when a process listing succeeded and Drobu wasn't in it. A
    /// sandboxed shell can't list processes, which must not read as "not running".
    public static func isAppConfirmedAbsent() -> Bool {
        let pgrep = Process()
        pgrep.executableURL = URL(fileURLWithPath: "/usr/bin/pgrep")
        pgrep.arguments = ["-x", "-U", String(getuid()), "Drobu"]
        pgrep.standardOutput = FileHandle.nullDevice
        pgrep.standardError = FileHandle.nullDevice
        guard (try? pgrep.run()) != nil else { return false }
        pgrep.waitUntilExit()
        return isAbsent(pgrepStatus: pgrep.terminationStatus)
    }

    /// `pgrep` exits 0 for a match, 1 for none, and higher when it failed.
    static func isAbsent(pgrepStatus: Int32) -> Bool { pgrepStatus == 1 }

    /// The app that contains the command at `helper`, or nil when it was run from
    /// outside a bundle. Pass a path with symlinks resolved.
    public static func appBundle(containing helper: URL) -> URL? {
        let contents = helper.deletingLastPathComponent().deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        guard contents.lastPathComponent == "Contents", app.pathExtension == "app" else { return nil }
        return app
    }
}
