import Foundation

/// Wording for the menu's information lines.
public enum MenuText {
    /// `formatTime` turns the end of a timed session into a short clock time.
    public static func status(enabled: Bool, offAt: Date?, formatTime: (Date) -> String) -> String {
        guard enabled else { return "Off — normal sleep" }
        let base = "Staying awake — lid can close"
        return offAt.map { "\(base) (until \(formatTime($0)))" } ?? base
    }

    public static func battery(_ b: BatteryStatus) -> String {
        "Battery \(b.percent)%\(b.onAC ? " · on power" : "")"
    }

    public static func displaySleep(minutes: Int) -> String {
        minutes == 0 ? "Screen never turns off by itself" : "Screen turns off after \(minutes) min idle"
    }

    public static func lowBatteryOff(percent: Int) -> String {
        "Battery at \(percent)%. Normal sleep is back on."
    }

    public static func stayAwakeFor(hours: Int) -> String {
        "\(hours) hour\(hours == 1 ? "" : "s")"
    }
}
