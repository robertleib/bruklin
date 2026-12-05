import Foundation

/// brüklin's on/off state. The app calls `tick()` every couple of seconds and
/// `checkBattery()` every minute; everything else is a direct response to the menu.
/// Time comes from an injected clock so timed sessions can be tested.
public final class SleepController {
    public enum Event: Equatable {
        /// A timed session ended and normal sleep is back on.
        case timerExpired
        /// The lid closed while on, so the screen was turned off (and locked).
        case lockedOnLidClose
        /// Turned off because the battery reached this percentage while off AC power.
        case lowBatteryOff(percent: Int)
    }

    public private(set) var isEnabled = false
    /// When a timed session ends; nil when on indefinitely or off.
    public private(set) var offAt: Date?
    public var autoOffOnLowBattery: Bool
    public let lowBatteryPercent: Int

    private let power: SystemPower
    private let now: () -> Date
    private var lidWasClosed = false

    public init(power: SystemPower,
                autoOffOnLowBattery: Bool = true,
                lowBatteryPercent: Int = 15,
                now: @escaping () -> Date = Date.init) {
        self.power = power
        self.autoOffOnLowBattery = autoOffOnLowBattery
        self.lowBatteryPercent = lowBatteryPercent
        self.now = now
    }

    /// Adopts the system's real state, e.g. at launch after a crash left sleep disabled.
    public func syncFromSystem() {
        isEnabled = power.sleepDisabled()
        offAt = nil
        if isEnabled { lidWasClosed = power.lidClosed() }
    }

    /// Turns on, for `duration` seconds or until turned off. If the system change
    /// fails (for example the password prompt is cancelled), nothing changes.
    @discardableResult
    public func enable(for duration: TimeInterval? = nil) -> Bool {
        guard power.setSleepDisabled(true) else { return false }
        if !isEnabled { lidWasClosed = power.lidClosed() }   // a lid already closed isn't a new close
        isEnabled = true
        offAt = duration.map { now().addingTimeInterval($0) }
        return true
    }

    /// Restores normal sleep. If the system change fails, stays on.
    @discardableResult
    public func disable() -> Bool {
        guard power.setSleepDisabled(false) else { return false }
        isEnabled = false
        offAt = nil
        return true
    }

    @discardableResult
    public func toggle() -> Bool { isEnabled ? disable() : enable() }

    /// Ends an expired timed session, and locks the screen once each time the lid closes.
    public func tick() -> Event? {
        guard isEnabled else { return nil }
        if let offAt, now() >= offAt {
            return disable() ? .timerExpired : nil
        }
        let closed = power.lidClosed()
        defer { lidWasClosed = closed }
        if closed && !lidWasClosed {
            power.lockScreen()
            return .lockedOnLidClose
        }
        return nil
    }

    /// Turns off when the setting is on, the Mac is off AC power and the battery is at
    /// or below `lowBatteryPercent`. Never turns off while plugged in.
    public func checkBattery() -> Event? {
        guard isEnabled, autoOffOnLowBattery,
              let b = power.battery(), !b.onAC, b.percent <= lowBatteryPercent else { return nil }
        return disable() ? .lowBatteryOff(percent: b.percent) : nil
    }

    /// Call when quitting: never leave sleep disabled behind.
    public func shutdown() {
        if isEnabled { disable() }
    }
}
