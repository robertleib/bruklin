import XCTest
@testable import BruklinCore

final class MacPowerTests: XCTestCase {
    private var runner: FakeRunner!
    private var admin: FakeAdmin!
    private var files: Set<String> = []
    private var power: MacPower!

    override func setUp() {
        runner = FakeRunner()
        admin = FakeAdmin()
        files = []
        power = MacPower(runner: runner, admin: admin,
                         fileExists: { [unowned self] in self.files.contains($0) },
                         makeTmpPath: { "/tmp/bruklin-sudoers-T" })
    }

    func testReadsSleepDisabledAndDisplaySleepFromPmset() {
        runner.responses["/usr/bin/pmset -g"] = CommandResult(status: 0, output: fixture("pmset-g-apple-silicon"))
        XCTAssertTrue(power.sleepDisabled())
        XCTAssertEqual(power.displaySleepMinutes(), 20)
    }

    func testPmsetFailureReadsAsNotDisabled() {
        XCTAssertFalse(power.sleepDisabled())
        XCTAssertNil(power.displaySleepMinutes())
    }

    func testSetUsesPasswordlessSudoWhenItWorks() {
        runner.responses["/usr/bin/sudo -n /usr/bin/pmset -a disablesleep 1"] = CommandResult(status: 0, output: "")
        XCTAssertTrue(power.setSleepDisabled(true))
        XCTAssertEqual(admin.commands, [])
    }

    func testSetFallsBackToAdminPrompt() {
        XCTAssertTrue(power.setSleepDisabled(false))
        XCTAssertEqual(runner.calls, ["/usr/bin/sudo -n /usr/bin/pmset -a disablesleep 0"])
        XCTAssertEqual(admin.commands, ["/usr/bin/pmset -a disablesleep 0"])
    }

    func testSetFailsWhenPromptCancelled() {
        admin.succeeds = false
        XCTAssertFalse(power.setSleepDisabled(true))
        XCTAssertEqual(admin.commands, ["/usr/bin/pmset -a disablesleep 1"])
    }

    func testBattery() {
        runner.responses["/usr/bin/pmset -g batt"] = CommandResult(status: 0, output: fixture("batt-apple-silicon-battery-low"))
        XCTAssertEqual(power.battery(), BatteryStatus(percent: 8, onAC: false, state: "discharging"))
    }

    func testLid() {
        let key = "/usr/sbin/ioreg -r -k AppleClamshellState -d 1"
        runner.responses[key] = CommandResult(status: 0, output: fixture("ioreg-apple-silicon-lid-closed"))
        XCTAssertTrue(power.lidClosed())
        runner.responses[key] = CommandResult(status: 0, output: fixture("ioreg-apple-silicon-lid-open"))
        XCTAssertFalse(power.lidClosed())
        runner.responses[key] = CommandResult(status: 0, output: fixture("ioreg-desktop-no-lid"))
        XCTAssertFalse(power.lidClosed())   // no lid: never "closed"
    }

    func testLockScreenTurnsDisplayOff() {
        power.lockScreen()
        XCTAssertEqual(runner.calls, ["/usr/bin/pmset displaysleepnow"])
    }

    func testPasswordlessInstalledChecksSudoersFile() {
        XCTAssertFalse(power.passwordlessInstalled())
        files.insert("/etc/sudoers.d/bruklin")
        XCTAssertTrue(power.passwordlessInstalled())
    }

    func testInstallPasswordlessRunsInstallCommandAsAdmin() {
        XCTAssertTrue(power.installPasswordless(for: "robbie"))
        XCTAssertEqual(admin.commands, [Sudoers.installCommand(for: "robbie", tmpPath: "/tmp/bruklin-sudoers-T")!])
    }

    func testInstallPasswordlessRefusesUnsafeUserWithoutPrompting() {
        XCTAssertFalse(power.installPasswordless(for: "rob'; rm -rf /"))
        XCTAssertEqual(admin.commands, [])
    }

    func testRemovePasswordless() {
        XCTAssertTrue(power.removePasswordless())
        XCTAssertEqual(admin.commands, ["rm -f /etc/sudoers.d/bruklin"])
    }

    func testDefaultTmpPathIsUnique() {
        let real = MacPower(runner: runner, admin: admin)
        XCTAssertTrue(real.installPasswordless(for: "robbie"))
        XCTAssertTrue(real.installPasswordless(for: "robbie"))
        XCTAssertEqual(admin.commands.count, 2)
        XCTAssertNotEqual(admin.commands[0], admin.commands[1])
        XCTAssertTrue(admin.commands[0].contains("/tmp/bruklin-sudoers-"))
    }
}

final class ProcessRunnerTests: XCTestCase {
    func testCapturesStdoutAndStatus() {
        let r = ProcessRunner().run("/bin/sh", ["-c", "echo hello; echo oops >&2; exit 3"])
        XCTAssertEqual(r, CommandResult(status: 3, output: "hello\n"))   // stderr is dropped
    }

    func testMissingExecutable() {
        XCTAssertEqual(ProcessRunner().run("/nonexistent/tool", []), CommandResult(status: -1, output: ""))
    }

    func testRealPmsetParses() throws {
        // Smoke test against this Mac's real pmset; on CI it's a macOS runner too.
        let out = ProcessRunner().run("/usr/bin/pmset", ["-g"])
        guard out.status == 0 else { throw XCTSkip("pmset unavailable") }
        XCTAssertNotNil(PmsetSettings.displaySleepMinutes(in: out.output))
    }
}
