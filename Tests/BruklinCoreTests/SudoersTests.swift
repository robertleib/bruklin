import XCTest
@testable import BruklinCore

final class SudoersTests: XCTestCase {
    func testValidUsernames() {
        for name in ["robbie", "robert.leib", "rob_leib", "rob-leib", "a", "R2D2", "_mbsetupuser"] {
            XCTAssertTrue(Sudoers.isValidUsername(name), name)
        }
    }

    func testRejectsUnsafeUsernames() {
        let bad = ["", " ", "rob leib", "rob'leib", "rob\"leib", "rob\nleib", "rob\tleib", "robbié", "röb",
                   "名前", "rob;rm", "rob$(id)", "rob`id`", "rob/leib", "rob\\leib", "rob,ALL", "-rob",
                   "rob=x", "rob:x", "rob#x", String(repeating: "a", count: 256)]
        for name in bad {
            XCTAssertFalse(Sudoers.isValidUsername(name), name.debugDescription)
            XCTAssertNil(Sudoers.rule(for: name), name.debugDescription)
            XCTAssertNil(Sudoers.installCommand(for: name, tmpPath: "/tmp/x"), name.debugDescription)
        }
    }

    func testMaxLengthUsername() {
        XCTAssertTrue(Sudoers.isValidUsername(String(repeating: "a", count: 255)))
    }

    func testRuleAllowsOnlyTheTwoPmsetCommands() {
        XCTAssertEqual(Sudoers.rule(for: "robbie"),
                       "robbie ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0")
    }

    func testInstallCommandValidatesThenInstallsAndCleansUp() throws {
        let cmd = try XCTUnwrap(Sudoers.installCommand(for: "robbie", tmpPath: "/tmp/bruklin-sudoers-T"))
        XCTAssertEqual(cmd,
            "printf '%s\\n' 'robbie ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0' " +
            "> /tmp/bruklin-sudoers-T && /usr/sbin/visudo -cf /tmp/bruklin-sudoers-T && " +
            "/usr/bin/install -m 0440 -o root -g wheel /tmp/bruklin-sudoers-T /etc/sudoers.d/bruklin; " +
            "rc=$?; rm -f /tmp/bruklin-sudoers-T; exit $rc")
    }

    func testRemoveCommand() {
        XCTAssertEqual(Sudoers.removeCommand, "rm -f /etc/sudoers.d/bruklin")
    }

    /// Runs the real install command's checking step (with visudo, but writing to a temp dir
    /// instead of /etc) to prove the rule is valid sudoers syntax.
    func testRuleParsesWithVisudo() throws {
        let visudo = "/usr/sbin/visudo"
        guard FileManager.default.isExecutableFile(atPath: visudo) else { throw XCTSkip("no visudo") }
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("bruklin-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        try (Sudoers.rule(for: "robbie")! + "\n").write(to: tmp, atomically: true, encoding: .utf8)
        let result = ProcessRunner().run(visudo, ["-cf", tmp.path])
        XCTAssertEqual(result.status, 0, result.output)
    }
}

final class AppleScriptTests: XCTestCase {
    func testEscapesQuotesAndBackslashes() {
        XCTAssertEqual(AppleScript.escape(#"say "hi" \ bye"#), #"say \"hi\" \\ bye"#)
        XCTAssertEqual(AppleScript.escape(#"\""#), #"\\\""#)   // backslash first, then quote
        XCTAssertEqual(AppleScript.escape("plain"), "plain")
        XCTAssertEqual(AppleScript.escape(""), "")
    }

    func testAdminShellScript() {
        XCTAssertEqual(AppleScript.adminShellScript("/usr/bin/pmset -a disablesleep 1"),
                       #"do shell script "/usr/bin/pmset -a disablesleep 1" with administrator privileges"#)
    }

    func testInstallCommandSurvivesEscaping() throws {
        // The install command contains single quotes and a backslash; the script must compile.
        let cmd = try XCTUnwrap(Sudoers.installCommand(for: "robbie", tmpPath: "/tmp/x"))
        let source = AppleScript.adminShellScript(cmd)
        XCTAssertTrue(source.contains(#"printf '%s\\n'"#))
        var err: NSDictionary?
        let script = try XCTUnwrap(NSAppleScript(source: source))
        XCTAssertTrue(script.compileAndReturnError(&err), "\(String(describing: err))")
    }

    func testRoundTripThroughAppleScript() throws {
        // Escaped text evaluates back to the original string inside AppleScript.
        let original = #"a "quoted" \path\ with 'single' quotes"#
        var err: NSDictionary?
        let script = try XCTUnwrap(NSAppleScript(source: "return \"\(AppleScript.escape(original))\""))
        let result = script.executeAndReturnError(&err)
        XCTAssertNil(err)
        XCTAssertEqual(result.stringValue, original)
    }
}
