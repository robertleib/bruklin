import Foundation

/// Reads values from `pmset -g` output.
public enum PmsetSettings {
    /// The value for `key`: the first whitespace-separated word after a line's leading key.
    /// Keys match whole words and case, so `sleep` doesn't match `Sleep On Power Button`
    /// or `displaysleep`. Returns nil when the key isn't listed.
    public static func value(for key: String, in output: String) -> String? {
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.count > 1, parts[0] == Substring(key) { return String(parts[1]) }
        }
        return nil
    }

    /// Whether `pmset -a disablesleep 1` is in effect. A missing line means it isn't:
    /// some macOS versions only list `SleepDisabled` once it has been set.
    public static func sleepDisabled(in output: String) -> Bool {
        value(for: "SleepDisabled", in: output) == "1"
    }

    /// Minutes until the display sleeps on the active power source; 0 means never.
    /// Ignores a trailing note such as "(display sleep prevented by …)".
    public static func displaySleepMinutes(in output: String) -> Int? {
        value(for: "displaysleep", in: output).flatMap { Int($0) }
    }
}

/// Battery state from `pmset -g batt`.
public struct BatteryStatus: Equatable {
    public var percent: Int
    /// True when the Mac draws from AC power, whether or not the battery is charging.
    public var onAC: Bool
    /// The state as pmset words it: "charging", "discharging", "charged",
    /// "finishing charge", "AC attached", and so on.
    public var state: String?

    public init(percent: Int, onAC: Bool, state: String? = nil) {
        self.percent = percent
        self.onAC = onAC
        self.state = state
    }

    /// Parses `pmset -g batt`. Returns nil when there is no battery (most desktops).
    /// A desktop on a UPS reports the UPS, which counts as being off AC power.
    public static func parse(_ output: String) -> BatteryStatus? {
        let lines = output.split(whereSeparator: \.isNewline).map(String.init)
        guard let source = lines.first(where: { $0.hasPrefix("Now drawing from") }) else { return nil }
        let onAC = source.contains("'AC Power'")
        for line in lines where line.hasPrefix(" -") {
            guard let pct = line.range(of: #"\d{1,3}%"#, options: .regularExpression),
                  let percent = Int(line[pct].dropLast()), (0...100).contains(percent) else { continue }
            let rest = line[pct.upperBound...].drop(while: { $0 == ";" || $0 == " " })
            let state = rest.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) }
            return BatteryStatus(percent: percent, onAC: onAC, state: state?.isEmpty == false ? state : nil)
        }
        return nil
    }
}

/// The laptop lid state from `ioreg -r -k AppleClamshellState -d 1`.
public enum Clamshell {
    /// True when the lid is closed, false when open, nil when the Mac has no lid.
    public static func isClosed(_ output: String) -> Bool? {
        guard let r = output.range(of: #""AppleClamshellState"\s*=\s*(Yes|No)"#, options: .regularExpression)
        else { return nil }
        return output[r].hasSuffix("Yes")
    }
}
