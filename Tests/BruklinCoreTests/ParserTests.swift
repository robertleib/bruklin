import XCTest
@testable import BruklinCore

final class PmsetSettingsTests: XCTestCase {
    func testAppleSiliconCapture() {
        let out = fixture("pmset-g-apple-silicon")   // captured on an M4 Pro, macOS 26
        XCTAssertTrue(PmsetSettings.sleepDisabled(in: out))
        XCTAssertEqual(PmsetSettings.displaySleepMinutes(in: out), 20)
        XCTAssertEqual(PmsetSettings.value(for: "hibernatefile", in: out), "/var/vm/sleepimage")
    }

    func testSleepDisabledMissingMeansNotDisabled() {
        let out = fixture("pmset-g-intel")
        XCTAssertNil(PmsetSettings.value(for: "SleepDisabled", in: out))
        XCTAssertFalse(PmsetSettings.sleepDisabled(in: out))
        XCTAssertEqual(PmsetSettings.displaySleepMinutes(in: out), 2)
    }

    func testSleepDisabledZero() {
        XCTAssertFalse(PmsetSettings.sleepDisabled(in: fixture("pmset-g-display-sleep-prevented")))
    }

    func testDisplaySleepWithPreventedSuffix() {
        XCTAssertEqual(PmsetSettings.displaySleepMinutes(in: fixture("pmset-g-display-sleep-prevented")), 10)
    }

    func testSpacesInsteadOfTabsAndNeverSleep() {
        let out = fixture("pmset-g-spaces-never-sleep")
        XCTAssertTrue(PmsetSettings.sleepDisabled(in: out))
        XCTAssertEqual(PmsetSettings.displaySleepMinutes(in: out), 0)
    }

    func testKeysMatchWholeWordsAndCase() {
        let out = fixture("pmset-g-apple-silicon")
        XCTAssertEqual(PmsetSettings.value(for: "sleep", in: out), "0")   // not "Sleep On Power Button"
        XCTAssertEqual(PmsetSettings.value(for: "Sleep", in: out), "On")
        XCTAssertNil(PmsetSettings.value(for: "sleepdisabled", in: out))
        XCTAssertNil(PmsetSettings.value(for: "display", in: out))
    }

    func testEmptyAndGarbageOutput() {
        XCTAssertFalse(PmsetSettings.sleepDisabled(in: ""))
        XCTAssertNil(PmsetSettings.displaySleepMinutes(in: ""))
        XCTAssertNil(PmsetSettings.displaySleepMinutes(in: " displaysleep\n"))   // key with no value
        XCTAssertNil(PmsetSettings.displaySleepMinutes(in: " displaysleep soon\n"))
    }

    func testWindowsLineEndings() {
        XCTAssertTrue(PmsetSettings.sleepDisabled(in: "System-wide power settings:\r\n SleepDisabled\t1\r\n"))
    }
}

final class BatteryStatusTests: XCTestCase {
    func testAppleSiliconChargingOnAC() {
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-apple-silicon-ac-charging")),
                       BatteryStatus(percent: 79, onAC: true, state: "charging"))
    }

    func testLowBatteryDischarging() {
        // Captured with a "Battery Warning: Early" line after the battery line.
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-apple-silicon-battery-low")),
                       BatteryStatus(percent: 8, onAC: false, state: "discharging"))
    }

    func testCharged() {
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-intel-ac-charged")),
                       BatteryStatus(percent: 100, onAC: true, state: "charged"))
    }

    func testFinishingCharge() {
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-finishing-charge")),
                       BatteryStatus(percent: 98, onAC: true, state: "finishing charge"))
    }

    func testACAttachedNotCharging() {
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-ac-not-charging")),
                       BatteryStatus(percent: 80, onAC: true, state: "AC attached"))
    }

    func testNoEstimate() {
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-intel-battery-no-estimate")),
                       BatteryStatus(percent: 54, onAC: false, state: "discharging"))
    }

    func testDesktopWithoutBattery() {
        XCTAssertNil(BatteryStatus.parse(fixture("batt-desktop-no-battery")))
    }

    func testDesktopOnUPSCountsAsOffAC() {
        XCTAssertEqual(BatteryStatus.parse(fixture("batt-desktop-ups")),
                       BatteryStatus(percent: 87, onAC: false, state: "discharging"))
    }

    func testEmptyAndMalformed() {
        XCTAssertNil(BatteryStatus.parse(""))
        XCTAssertNil(BatteryStatus.parse(" -InternalBattery-0\t50%; charging"))   // no source line
        XCTAssertNil(BatteryStatus.parse("Now drawing from 'AC Power'\n -InternalBattery-0\t500%; charging"))
        XCTAssertNil(BatteryStatus.parse("Now drawing from 'AC Power'\n -InternalBattery-0 present: true"))
    }

    func testPercentWithoutState() {
        XCTAssertEqual(BatteryStatus.parse("Now drawing from 'Battery Power'\n -InternalBattery-0\t42%"),
                       BatteryStatus(percent: 42, onAC: false, state: nil))
    }

    func testPercentInIdIsIgnored() {
        // Only the "NN%" token counts, not digits elsewhere on the line.
        let out = "Now drawing from 'Battery Power'\n -InternalBattery-0 (id=9999999)\t3%; discharging"
        XCTAssertEqual(BatteryStatus.parse(out)?.percent, 3)
    }
}

final class ClamshellTests: XCTestCase {
    func testOpen() { XCTAssertEqual(Clamshell.isClosed(fixture("ioreg-apple-silicon-lid-open")), false) }
    func testClosed() { XCTAssertEqual(Clamshell.isClosed(fixture("ioreg-apple-silicon-lid-closed")), true) }
    func testDesktopHasNoLid() { XCTAssertNil(Clamshell.isClosed(fixture("ioreg-desktop-no-lid"))) }

    func testIgnoresOtherClamshellKeys() {
        // "AppleClamshellCausesSleep" = Yes must not read as a closed lid.
        XCTAssertNil(Clamshell.isClosed(#""AppleClamshellCausesSleep" = Yes"#))
    }

    func testSpacingVariants() {
        XCTAssertEqual(Clamshell.isClosed(#""AppleClamshellState"=Yes"#), true)
        XCTAssertEqual(Clamshell.isClosed("\"AppleClamshellState\"  =  No"), false)
    }
}
