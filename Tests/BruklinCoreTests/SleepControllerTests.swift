import XCTest
@testable import BruklinCore

final class SleepControllerTests: XCTestCase {
    private var power: FakePower!
    private var clock: TestClock!
    private var controller: SleepController!

    override func setUp() {
        power = FakePower()
        clock = TestClock()
        controller = SleepController(power: power, now: { [unowned self] in self.clock.now })
    }

    // MARK: Enable and disable

    func testStartsOff() {
        XCTAssertFalse(controller.isEnabled)
        XCTAssertNil(controller.offAt)
        XCTAssertTrue(controller.autoOffOnLowBattery)
        XCTAssertEqual(controller.lowBatteryPercent, 15)
    }

    func testEnableAndDisable() {
        XCTAssertTrue(controller.enable())
        XCTAssertTrue(controller.isEnabled)
        XCTAssertTrue(power.disabled)
        XCTAssertTrue(controller.disable())
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(power.disabled)
        XCTAssertEqual(power.setCalls, [true, false])
    }

    func testToggle() {
        controller.toggle()
        XCTAssertTrue(controller.isEnabled)
        controller.toggle()
        XCTAssertFalse(controller.isEnabled)
    }

    func testFailedEnableLeavesStateOff() {
        power.setSucceeds = false   // e.g. the password prompt was cancelled
        XCTAssertFalse(controller.enable(for: 3600))
        XCTAssertFalse(controller.isEnabled)
        XCTAssertNil(controller.offAt)
    }

    func testFailedDisableStaysOn() {
        controller.enable()
        power.setSucceeds = false
        XCTAssertFalse(controller.disable())
        XCTAssertTrue(controller.isEnabled)   // the system is still awake, so say so
    }

    // MARK: Timed sessions

    func testTimedEnableEndsOnTime() {
        controller.enable(for: 2 * 3600)
        XCTAssertEqual(controller.offAt, clock.now.addingTimeInterval(7200))
        clock.advance(7199)
        XCTAssertNil(controller.tick())
        XCTAssertTrue(controller.isEnabled)
        clock.advance(1)
        XCTAssertEqual(controller.tick(), .timerExpired)
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(power.disabled)
        XCTAssertNil(controller.offAt)
    }

    func testTickLongAfterExpiryStillTurnsOff() {
        controller.enable(for: 60)
        clock.advance(86_400)   // the Mac was busy; the timer fires late
        XCTAssertEqual(controller.tick(), .timerExpired)
    }

    func testEnablingIndefinitelyClearsTimer() {
        controller.enable(for: 3600)
        controller.enable()
        XCTAssertNil(controller.offAt)
        clock.advance(7200)
        XCTAssertNil(controller.tick())
        XCTAssertTrue(controller.isEnabled)
    }

    func testNewTimedSessionReplacesOld() {
        controller.enable(for: 3600)
        clock.advance(1800)
        controller.enable(for: 4 * 3600)
        XCTAssertEqual(controller.offAt, clock.now.addingTimeInterval(4 * 3600))
    }

    func testDisableClearsTimer() {
        controller.enable(for: 3600)
        controller.disable()
        XCTAssertNil(controller.offAt)
    }

    func testExpiryWhoseDisableFailsStaysOnAndRetries() {
        controller.enable(for: 60)
        clock.advance(61)
        power.setSucceeds = false
        XCTAssertNil(controller.tick())
        XCTAssertTrue(controller.isEnabled)
        power.setSucceeds = true
        XCTAssertEqual(controller.tick(), .timerExpired)
    }

    func testTickWhileOffDoesNothing() {
        power.lidIsClosed = true
        XCTAssertNil(controller.tick())
        XCTAssertEqual(power.lockCount, 0)
        XCTAssertEqual(power.setCalls, [])
    }

    // MARK: Lid

    func testLocksOncePerLidClose() {
        controller.enable()
        XCTAssertNil(controller.tick())               // open
        power.lidIsClosed = true
        XCTAssertEqual(controller.tick(), .lockedOnLidClose)
        XCTAssertNil(controller.tick())               // still closed: no second lock
        XCTAssertNil(controller.tick())
        power.lidIsClosed = false
        XCTAssertNil(controller.tick())               // opened
        power.lidIsClosed = true
        XCTAssertEqual(controller.tick(), .lockedOnLidClose)   // closed again
        XCTAssertEqual(power.lockCount, 2)
    }

    func testEnablingWithLidAlreadyClosedDoesNotLock() {
        power.lidIsClosed = true   // e.g. clamshell mode with an external display
        controller.enable()
        XCTAssertNil(controller.tick())
        XCTAssertEqual(power.lockCount, 0)
        power.lidIsClosed = false
        XCTAssertNil(controller.tick())
        power.lidIsClosed = true
        XCTAssertEqual(controller.tick(), .lockedOnLidClose)
    }

    func testLidStateFromBeforeTurningOffIsForgotten() {
        controller.enable()
        power.lidIsClosed = true
        XCTAssertEqual(controller.tick(), .lockedOnLidClose)
        controller.disable()
        controller.enable()   // re-enabled with the lid still closed
        XCTAssertNil(controller.tick())
        XCTAssertEqual(power.lockCount, 1)
    }

    func testReEnableWhileOnKeepsLidHistory() {
        controller.enable()
        controller.enable(for: 3600)   // switching to a timed session isn't a lid event
        power.lidIsClosed = true
        XCTAssertEqual(controller.tick(), .lockedOnLidClose)
    }

    func testTimerExpiryTakesPriorityOverLid() {
        controller.enable(for: 60)
        clock.advance(60)
        power.lidIsClosed = true
        XCTAssertEqual(controller.tick(), .timerExpired)
        XCTAssertEqual(power.lockCount, 0)
    }

    // MARK: Battery

    func testAutoOffAtThresholdOnBattery() {
        controller.enable()
        power.batteryStatus = BatteryStatus(percent: 15, onAC: false)
        XCTAssertEqual(controller.checkBattery(), .lowBatteryOff(percent: 15))
        XCTAssertFalse(controller.isEnabled)
        XCTAssertFalse(power.disabled)
    }

    func testNoAutoOffAboveThreshold() {
        controller.enable()
        power.batteryStatus = BatteryStatus(percent: 16, onAC: false)
        XCTAssertNil(controller.checkBattery())
        XCTAssertTrue(controller.isEnabled)
    }

    func testNeverAutoOffOnAC() {
        controller.enable()
        power.batteryStatus = BatteryStatus(percent: 2, onAC: true, state: "AC attached")
        XCTAssertNil(controller.checkBattery())
        XCTAssertTrue(controller.isEnabled)
    }

    func testNoAutoOffWhenSettingIsOff() {
        controller.autoOffOnLowBattery = false
        controller.enable()
        power.batteryStatus = BatteryStatus(percent: 5, onAC: false)
        XCTAssertNil(controller.checkBattery())
        XCTAssertTrue(controller.isEnabled)
    }

    func testNoAutoOffWithoutBattery() {
        controller.enable()
        power.batteryStatus = nil   // desktop
        XCTAssertNil(controller.checkBattery())
        XCTAssertTrue(controller.isEnabled)
    }

    func testBatteryCheckWhileOffDoesNothing() {
        power.batteryStatus = BatteryStatus(percent: 1, onAC: false)
        XCTAssertNil(controller.checkBattery())
        XCTAssertEqual(power.setCalls, [])
    }

    func testAutoOffWhoseDisableFailsReportsNothing() {
        controller.enable()
        power.batteryStatus = BatteryStatus(percent: 10, onAC: false)
        power.setSucceeds = false
        XCTAssertNil(controller.checkBattery())
        XCTAssertTrue(controller.isEnabled)
    }

    func testCustomThreshold() {
        let c = SleepController(power: power, autoOffOnLowBattery: true, lowBatteryPercent: 30, now: { self.clock.now })
        c.enable()
        power.batteryStatus = BatteryStatus(percent: 30, onAC: false)
        XCTAssertEqual(c.checkBattery(), .lowBatteryOff(percent: 30))
    }

    // MARK: Startup and quit

    func testStartupSyncsFromRealState() {
        power.disabled = true   // left on by a previous run
        controller.syncFromSystem()
        XCTAssertTrue(controller.isEnabled)
        XCTAssertNil(controller.offAt)
        XCTAssertEqual(power.setCalls, [])   // reading state changes nothing
    }

    func testStartupSyncWithLidClosedDoesNotLock() {
        power.disabled = true
        power.lidIsClosed = true
        controller.syncFromSystem()
        XCTAssertNil(controller.tick())
        XCTAssertEqual(power.lockCount, 0)
    }

    func testStartupSyncWhenOff() {
        controller.enable(for: 60)
        power.disabled = false   // someone ran `sudo pmset -a disablesleep 0`
        controller.syncFromSystem()
        XCTAssertFalse(controller.isEnabled)
        XCTAssertNil(controller.offAt)
    }

    func testQuitRestoresSleep() {
        controller.enable()
        controller.shutdown()
        XCTAssertFalse(power.disabled)
        XCTAssertFalse(controller.isEnabled)
    }

    func testQuitWhileOffChangesNothing() {
        controller.shutdown()
        XCTAssertEqual(power.setCalls, [])
    }

    func testDefaultClockIsRealTime() {
        let c = SleepController(power: power)
        let before = Date()
        c.enable(for: 60)
        let offAt = try! XCTUnwrap(c.offAt)
        XCTAssertGreaterThanOrEqual(offAt, before.addingTimeInterval(60))
        XCTAssertLessThan(offAt, Date().addingTimeInterval(61))
    }
}

final class MenuTextTests: XCTestCase {
    func testStatus() {
        let t = Date(timeIntervalSince1970: 0)
        XCTAssertEqual(MenuText.status(enabled: false, offAt: nil, formatTime: { _ in "x" }), "Off — normal sleep")
        XCTAssertEqual(MenuText.status(enabled: false, offAt: t, formatTime: { _ in "x" }), "Off — normal sleep")
        XCTAssertEqual(MenuText.status(enabled: true, offAt: nil, formatTime: { _ in "x" }), "Staying awake — lid can close")
        XCTAssertEqual(MenuText.status(enabled: true, offAt: t, formatTime: { _ in "3:00 PM" }),
                       "Staying awake — lid can close (until 3:00 PM)")
    }

    func testBattery() {
        XCTAssertEqual(MenuText.battery(BatteryStatus(percent: 79, onAC: true)), "Battery 79% · on power")
        XCTAssertEqual(MenuText.battery(BatteryStatus(percent: 8, onAC: false)), "Battery 8%")
    }

    func testDisplaySleep() {
        XCTAssertEqual(MenuText.displaySleep(minutes: 0), "Screen never turns off by itself")
        XCTAssertEqual(MenuText.displaySleep(minutes: 5), "Screen turns off after 5 min idle")
    }

    func testOtherText() {
        XCTAssertEqual(MenuText.lowBatteryOff(percent: 12), "Battery at 12%. Normal sleep is back on.")
        XCTAssertEqual(MenuText.stayAwakeFor(hours: 1), "1 hour")
        XCTAssertEqual(MenuText.stayAwakeFor(hours: 4), "4 hours")
    }
}
