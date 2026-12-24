import CoreFoundation
import DrobuControl
import Foundation

/// Listens for `drobu` commands on a named message port and answers on the main
/// thread. The port lives until the process exits.
@MainActor
final class RemoteControlServer {
    private final class Responder {
        let respond: @MainActor (Data) -> Data
        init(_ respond: @escaping @MainActor (Data) -> Data) { self.respond = respond }
    }

    private let port: CFMessagePort

    /// Nil when the name is taken, by another copy of Drobu or by this one.
    init?(portName: String = ControlChannel.portName, respond: @escaping @MainActor (Data) -> Data) {
        let responder = Unmanaged.passRetained(Responder(respond))
        var context = CFMessagePortContext(
            version: 0, info: responder.toOpaque(), retain: nil, release: nil, copyDescription: nil)
        var isInfoUnused = DarwinBoolean(false)
        let callback: CFMessagePortCallBack = { _, _, data, info in
            guard let info else { return nil }
            let request = data.map { $0 as Data } ?? Data()
            let responder = Unmanaged<Responder>.fromOpaque(info).takeUnretainedValue().respond
            // The run loop source is on the main run loop, so this is the main thread.
            let reply = MainActor.assumeIsolated { responder(request) }
            return Unmanaged.passRetained(reply as CFData)
        }
        // Within one process CF hands back the existing port instead of failing, and
        // reports that by leaving `info` unused.
        guard let port = CFMessagePortCreateLocal(nil, portName as CFString, callback, &context, &isInfoUnused),
              !isInfoUnused.boolValue
        else {
            responder.release()
            return nil
        }
        self.port = port
        // Common modes, so commands are answered while a menu or alert is open.
        CFRunLoopAddSource(CFRunLoopGetMain(), CFMessagePortCreateRunLoopSource(nil, port, 0), .commonModes)
    }
}
