import Foundation

/// What the state machine needs from the system. `MacPower` is the real one; tests use a fake.
public protocol SystemPower: AnyObject {
    func sleepDisabled() -> Bool
    func setSleepDisabled(_ on: Bool) -> Bool
    func battery() -> BatteryStatus?
    /// True when a laptop lid is closed. False when it's open or there's no lid.
    func lidClosed() -> Bool
    func lockScreen()
}

/// Talks to `pmset`, `ioreg` and `sudo` on this Mac.
public final class MacPower: SystemPower {
    private let runner: CommandRunner
    private let admin: AdminRunner
    private let fileExists: (String) -> Bool
    private let makeTmpPath: () -> String

    public init(runner: CommandRunner = ProcessRunner(),
                admin: AdminRunner = AppleScriptAdminRunner(),
                fileExists: @escaping (String) -> Bool = { FileManager.default.fileExists(atPath: $0) },
                makeTmpPath: @escaping () -> String = { "/tmp/bruklin-sudoers-\(UUID().uuidString)" }) {
        self.runner = runner
        self.admin = admin
        self.fileExists = fileExists
        self.makeTmpPath = makeTmpPath
    }

    private func pmsetSettings() -> String { runner.run("/usr/bin/pmset", ["-g"]).output }

    public func sleepDisabled() -> Bool { PmsetSettings.sleepDisabled(in: pmsetSettings()) }

    public func displaySleepMinutes() -> Int? { PmsetSettings.displaySleepMinutes(in: pmsetSettings()) }

    /// Tries the passwordless sudo rule first, then falls back to the admin password prompt.
    public func setSleepDisabled(_ on: Bool) -> Bool {
        let value = on ? "1" : "0"
        if runner.run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", value]).status == 0 {
            return true
        }
        return admin.runAsAdmin("/usr/bin/pmset -a disablesleep \(value)")
    }

    public func battery() -> BatteryStatus? {
        BatteryStatus.parse(runner.run("/usr/bin/pmset", ["-g", "batt"]).output)
    }

    public func lidClosed() -> Bool {
        Clamshell.isClosed(runner.run("/usr/sbin/ioreg", ["-r", "-k", "AppleClamshellState", "-d", "1"]).output) ?? false
    }

    /// Turns the display off right away. With "Require password immediately" set in
    /// Lock Screen settings, this locks the Mac. The system keeps running.
    public func lockScreen() { _ = runner.run("/usr/bin/pmset", ["displaysleepnow"]) }

    public func passwordlessInstalled() -> Bool { fileExists(Sudoers.path) }

    public func installPasswordless(for user: String) -> Bool {
        guard let cmd = Sudoers.installCommand(for: user, tmpPath: makeTmpPath()) else { return false }
        return admin.runAsAdmin(cmd)
    }

    public func removePasswordless() -> Bool { admin.runAsAdmin(Sudoers.removeCommand) }
}
