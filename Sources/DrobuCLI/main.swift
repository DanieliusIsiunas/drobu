import DrobuControl
import Foundation

let unreachable = "Drobu couldn't be reached. This shell may be sandboxed, or Drobu may need to be quit and reopened."

func finish(_ message: String, _ code: ControlExitCode) -> Never {
    let output = code == .success ? FileHandle.standardOutput : FileHandle.standardError
    output.write(Data((message + "\n").utf8))
    exit(code.rawValue)
}

/// Opens the Drobu this command belongs to, without bringing it to the front,
/// and retries until it answers. Returns nil when it never does.
func openAppAndSend(_ request: ControlRequest) throws -> ControlReply? {
    guard let helper = Bundle.main.executableURL?.resolvingSymlinksInPath(),
          let app = ControlClient.appBundle(containing: helper)
    else { return nil }

    let open = Process()
    open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    open.arguments = ["-g", app.path]
    try open.run()
    open.waitUntilExit()

    let giveUp = Date().addingTimeInterval(10)
    while Date() < giveUp {
        do {
            return try ControlClient.send(request)
        } catch ControlClient.Failure.noPort {
            Thread.sleep(forTimeInterval: 0.2)
        }
    }
    return nil
}

do {
    guard case .send(let request) = try CommandLineParser.parse(Array(CommandLine.arguments.dropFirst())) else {
        finish(CommandLineParser.usage, .success)
    }

    let reply: ControlReply
    do {
        reply = try ControlClient.send(request)
    } catch ControlClient.Failure.noPort {
        if case .awake = request {
            guard let late = try openAppAndSend(request) else { finish(unreachable, .unreachable) }
            reply = late
        } else if !ControlClient.isAppConfirmedAbsent() {
            finish(unreachable, .unreachable)
        } else if request == .stop {
            finish("Drobu isn't running, so there is nothing to stop.", .success)
        } else {
            finish("Drobu isn't running.", .unreachable)
        }
    }
    finish(ReplyFormatter.sentence(for: reply), ReplyFormatter.exitCode(for: reply.outcome))
} catch let failure as CommandLineFailure {
    finish(failure.message, failure.exitCode)
} catch {
    finish("Drobu didn't answer in time, but it may still act on the request. Check `drobu status`.", .unreachable)
}
