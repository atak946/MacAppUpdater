import Foundation

/// Builds the root shell commands used while uninstalling. Paths are single-quoted, so the shell
/// never interprets them, and every precondition is checked again as root, after the prompt.
enum AdministratorCommand {
    /// Kills `pids`, but only those still running from inside `bundle` (a PID may have been reused).
    static func kill(_ pids: [pid_t], in bundle: URL) -> String {
        pids.map { pid in
            "case \"$(/bin/ps -p \(pid) -o comm=)\" in \(quoted(bundle.path + "/"))*) /bin/kill -9 \(pid);; esac; "
        }
        .joined()
    }

    /// Moves `source` to `destination`; refuses symbolic links and never overwrites.
    static func move(_ source: URL, to destination: URL) -> String {
        let from = quoted(source.path)
        let to = quoted(destination.path)
        let folder = quoted(destination.deletingLastPathComponent().path)
        return "[ -d \(from) ] && [ ! -L \(from) ] && [ -d \(folder) ] && [ ! -L \(folder) ] "
            + "&& [ ! -e \(to) ] && /bin/mv \(from) \(to)"
    }

    static func appleScript(for command: String, prompt: String) -> String {
        "do shell script \(literal(command)) with prompt \(literal(prompt)) with administrator privileges"
    }

    private static func quoted(_ argument: String) -> String {
        "'" + argument.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private static func literal(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

/// Runs a command as root after the standard macOS administrator password dialog.
struct AdministratorShell: Sendable {
    private static let osascript = "/usr/bin/osascript"
    /// AppleScript's error number for a dismissed dialog.
    private static let cancelledMarker = "(-128)"

    var runner: any CommandRunner = ProcessCommandRunner()

    /// Throws `CocoaError.userCancelled` when the user dismisses the password dialog.
    func run(_ command: String, prompt: String) async throws {
        do {
            _ = try await runner.run(
                Self.osascript, arguments: ["-e", AdministratorCommand.appleScript(for: command, prompt: prompt)]
            )
        } catch UpdaterError.commandFailed(_, _, let output) where output.contains(Self.cancelledMarker) {
            throw CocoaError(.userCancelled)
        }
    }
}
