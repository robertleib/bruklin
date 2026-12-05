import Foundation

/// The result of running a command: its exit status and its standard output.
public struct CommandResult: Equatable {
    public var status: Int32
    public var output: String

    public init(status: Int32, output: String) {
        self.status = status
        self.output = output
    }
}

/// Runs external commands. Tests inject a fake; the app uses `ProcessRunner`.
public protocol CommandRunner {
    func run(_ path: String, _ args: [String]) -> CommandResult
}

/// Runs a command with `Process`, capturing standard output and discarding standard error.
public struct ProcessRunner: CommandRunner {
    public init() {}

    public func run(_ path: String, _ args: [String]) -> CommandResult {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return CommandResult(status: -1, output: "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return CommandResult(status: p.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }
}

/// Runs a shell command as root after asking for an administrator password.
public protocol AdminRunner {
    func runAsAdmin(_ command: String) -> Bool
}

/// Shows the standard macOS admin password prompt via AppleScript's
/// `do shell script … with administrator privileges`.
public struct AppleScriptAdminRunner: AdminRunner {
    public init() {}

    public func runAsAdmin(_ command: String) -> Bool {
        var err: NSDictionary?
        NSAppleScript(source: AppleScript.adminShellScript(command))?.executeAndReturnError(&err)
        return err == nil
    }
}

public enum AppleScript {
    /// Escapes text for use inside a double-quoted AppleScript string literal.
    public static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }

    /// The AppleScript source that runs `command` as root after a password prompt.
    public static func adminShellScript(_ command: String) -> String {
        "do shell script \"\(escape(command))\" with administrator privileges"
    }
}
