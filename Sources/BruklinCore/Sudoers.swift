import Foundation

/// The optional sudoers rule that lets one user run only
/// `pmset -a disablesleep 0` and `pmset -a disablesleep 1` without a password.
public enum Sudoers {
    public static let path = "/etc/sudoers.d/bruklin"

    /// macOS short user names: ASCII letters, digits, `.`, `_` and `-`, not starting with `-`.
    /// Anything else is rejected rather than escaped: the name ends up in a shell command
    /// run as root and in a sudoers file.
    public static func isValidUsername(_ user: String) -> Bool {
        guard !user.isEmpty, user.utf8.count <= 255, !user.hasPrefix("-") else { return false }
        return user.unicodeScalars.allSatisfy { s in
            s.isASCII && (CharacterSet.alphanumerics.contains(s) || s == "." || s == "_" || s == "-")
        }
    }

    /// The rule line, or nil for an unsafe user name.
    public static func rule(for user: String) -> String? {
        guard isValidUsername(user) else { return nil }
        return "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
    }

    /// The root shell command that writes the rule to `tmpPath`, checks it with
    /// `visudo -c`, installs it with mode 0440 and removes the temporary file.
    /// Nil for an unsafe user name.
    public static func installCommand(for user: String, tmpPath: String) -> String? {
        guard let rule = rule(for: user) else { return nil }
        return "printf '%s\\n' '\(rule)' > \(tmpPath) && /usr/sbin/visudo -cf \(tmpPath) && " +
               "/usr/bin/install -m 0440 -o root -g wheel \(tmpPath) \(path); rc=$?; rm -f \(tmpPath); exit $rc"
    }

    public static var removeCommand: String { "rm -f \(path)" }
}
