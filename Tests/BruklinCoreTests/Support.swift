import Foundation
@testable import BruklinCore

/// Loads a captured command output from Tests/BruklinCoreTests/Fixtures.
func fixture(_ name: String) -> String {
    guard let url = Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"),
          let text = try? String(contentsOf: url, encoding: .utf8) else {
        fatalError("Missing fixture \(name).txt")
    }
    return text
}

/// Records every command and answers from a table keyed by "path arg arg…".
final class FakeRunner: CommandRunner {
    var responses: [String: CommandResult] = [:]
    private(set) var calls: [String] = []

    func run(_ path: String, _ args: [String]) -> CommandResult {
        let key = ([path] + args).joined(separator: " ")
        calls.append(key)
        return responses[key] ?? CommandResult(status: 1, output: "")
    }
}

final class FakeAdmin: AdminRunner {
    var succeeds = true
    private(set) var commands: [String] = []

    func runAsAdmin(_ command: String) -> Bool {
        commands.append(command)
        return succeeds
    }
}

/// An in-memory Mac for the state machine.
final class FakePower: SystemPower {
    var disabled = false
    var setSucceeds = true
    var batteryStatus: BatteryStatus?
    var lidIsClosed = false
    private(set) var setCalls: [Bool] = []
    private(set) var lockCount = 0

    func sleepDisabled() -> Bool { disabled }

    func setSleepDisabled(_ on: Bool) -> Bool {
        setCalls.append(on)
        guard setSucceeds else { return false }
        disabled = on
        return true
    }

    func battery() -> BatteryStatus? { batteryStatus }
    func lidClosed() -> Bool { lidIsClosed }
    func lockScreen() { lockCount += 1 }
}

/// A clock the test moves by hand.
final class TestClock {
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    func advance(_ seconds: TimeInterval) { now = now.addingTimeInterval(seconds) }
}
