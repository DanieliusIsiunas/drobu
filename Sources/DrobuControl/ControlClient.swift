import CoreFoundation
import Foundation

/// The command's end of the control channel.
public enum ControlClient {
    public enum Failure: Error, Equatable {
        /// No running app owns the port.
        case notRunning
        /// The app owns the port but sent no usable reply in time.
        case noAnswer
    }

    public static func send(
        _ request: ControlRequest,
        portName: String = ControlChannel.portName,
        timeout: TimeInterval = 5
    ) throws -> ControlReply {
        guard let port = CFMessagePortCreateRemote(nil, portName as CFString) else { throw Failure.notRunning }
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

    /// The app that contains the command at `helper`, or nil when it was run from
    /// outside a bundle. Pass a path with symlinks resolved.
    public static func appBundle(containing helper: URL) -> URL? {
        let contents = helper.deletingLastPathComponent().deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        guard contents.lastPathComponent == "Contents", app.pathExtension == "app" else { return nil }
        return app
    }
}
