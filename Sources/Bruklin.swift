// brüklin — No sleep till brüklin.
// (A nod to the Beastie Boys' "No Sleep till brüklin.")
//
// A tiny macOS menu bar app that keeps your Mac awake, even with the lid closed,
// so long-running work (builds, downloads, AI coding agents reachable from your
// phone) keeps going. The screen still turns off and locks as usual.
//
// How it works: `pmset -a disablesleep 1` stops the system from sleeping,
// including on lid close. That needs root, so brüklin can install a narrow
// sudoers rule (only `pmset -a disablesleep 0|1`), or asks for your password.

import Cocoa
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var batteryTimer: Timer?
    private var offTimer: Timer?
    private var offAt: Date?
    private var lidTimer: Timer?
    private var lidWasClosed = false

    private var enabled = false
    private let defaults = UserDefaults.standard
    private var autoOffOnLowBattery: Bool {
        get { defaults.object(forKey: "autoOffLowBattery") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "autoOffLowBattery") }
    }
    private let lowBatteryPercent = 15

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        enabled = Power.sleepCurrentlyDisabled()   // stay in sync with the real system state
        batteryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.checkBattery()
        }
        updateLidWatcher()
        refresh()
        if !defaults.bool(forKey: "welcomed") {
            defaults.set(true, forKey: "welcomed")
            DispatchQueue.main.async { self.showWelcome() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if enabled { _ = Power.setSleepDisabled(false) }   // never leave sleep disabled behind us
    }

    // MARK: - Menu

    /// Menu bar icon while on: the Brooklyn Bridge, drawn in code so it stays crisp at any scale.
    private static let bridgeIcon: NSImage = {
        let img = NSImage(size: NSSize(width: 24, height: 16), flipped: false) { _ in
            NSColor.black.setFill(); NSColor.black.setStroke()
            // deck
            NSBezierPath(rect: NSRect(x: 0, y: 3.5, width: 24, height: 1.5)).fill()
            // towers with pointed (gothic) arch openings
            for x in [6.0, 18.0] {
                let t = NSBezierPath()
                t.move(to: NSPoint(x: x - 2, y: 0.5)); t.line(to: NSPoint(x: x + 2, y: 0.5))
                t.line(to: NSPoint(x: x + 2, y: 15)); t.line(to: NSPoint(x: x - 2, y: 15)); t.close()
                // pointed arch opening, wound the other way so nonzero fill leaves it empty
                t.move(to: NSPoint(x: x - 0.9, y: 5)); t.line(to: NSPoint(x: x - 0.9, y: 10))
                t.line(to: NSPoint(x: x, y: 12)); t.line(to: NSPoint(x: x + 0.9, y: 10))
                t.line(to: NSPoint(x: x + 0.9, y: 5)); t.close()
                t.windingRule = .nonZero; t.fill()
            }
            // main cables
            let c = NSBezierPath(); c.lineWidth = 1.1
            c.move(to: NSPoint(x: 0, y: 6.5)); c.curve(to: NSPoint(x: 6, y: 14), controlPoint1: NSPoint(x: 3, y: 7.5), controlPoint2: NSPoint(x: 5, y: 11))
            c.move(to: NSPoint(x: 6, y: 14)); c.curve(to: NSPoint(x: 18, y: 14), controlPoint1: NSPoint(x: 10, y: 5.5), controlPoint2: NSPoint(x: 14, y: 5.5))
            c.move(to: NSPoint(x: 18, y: 14)); c.curve(to: NSPoint(x: 24, y: 6.5), controlPoint1: NSPoint(x: 19, y: 11), controlPoint2: NSPoint(x: 21, y: 7.5))
            c.stroke()
            // suspenders
            let s = NSBezierPath(); s.lineWidth = 0.6
            for x in [9.0, 12.0, 15.0, 2.5, 21.5] {
                let top: Double = (x == 12) ? 8.0 : (x == 2.5 || x == 21.5) ? 8.3 : 9.4
                s.move(to: NSPoint(x: x, y: 5)); s.line(to: NSPoint(x: x, y: top))
            }
            s.stroke()
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "brüklin: awake"
        return img
    }()

    private func refresh() {
        let image = enabled
            ? Self.bridgeIcon
            : NSImage(systemSymbolName: "zzz", accessibilityDescription: "brüklin: off")
        image?.isTemplate = true
        statusItem.button?.image = image
        statusItem.button?.toolTip = enabled ? "No sleep till brüklin" : "brüklin (off)"

        let menu = NSMenu()
        var status = enabled ? "Staying awake — lid can close" : "Off — normal sleep"
        if enabled, let offAt {
            let f = DateFormatter(); f.timeStyle = .short
            status += " (until \(f.string(from: offAt)))"
        }
        menu.addItem(label(status))
        if let batt = Power.battery() {
            menu.addItem(label("Battery \(batt.percent)%\(batt.onAC ? " · on power" : "")"))
        }
        menu.addItem(.separator())

        menu.addItem(item(enabled ? "Let It Sleep" : "No Sleep till brüklin", #selector(toggle), key: "b"))
        if !enabled {
            let timed = NSMenuItem(title: "Stay Awake For…", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for hours in [1, 2, 4, 8] {
                let i = item("\(hours) hour\(hours == 1 ? "" : "s")", #selector(enableFor(_:)))
                i.tag = hours
                sub.addItem(i)
            }
            timed.submenu = sub
            menu.addItem(timed)
        }
        menu.addItem(.separator())

        menu.addItem(item("Lock Screen Now", #selector(lockNow)))
        menu.addItem(label("Tip: ⌃⌘Q locks from anywhere"))
        if let ds = Power.displaySleepMinutes() {
            menu.addItem(label(ds == 0 ? "Screen never turns off by itself" : "Screen turns off after \(ds) min idle"))
        }
        menu.addItem(item("Lock Screen & Display Settings…", #selector(openLockSettings)))
        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        let sm = NSMenu()
        let low = item("Turn Off Below \(lowBatteryPercent)% Battery", #selector(toggleLowBattery))
        low.state = autoOffOnLowBattery ? .on : .off
        sm.addItem(low)
        if #available(macOS 13.0, *) {
            let login = item("Open at Login", #selector(toggleLogin))
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
            sm.addItem(login)
        }
        let pw = item(Power.passwordlessInstalled() ? "Passwordless Toggle: Installed ✓" : "Set Up Passwordless Toggle…",
                      #selector(setupPasswordless))
        sm.addItem(pw)
        if Power.passwordlessInstalled() {
            sm.addItem(item("Remove Passwordless Toggle", #selector(removePasswordless)))
        }
        sm.addItem(.separator())
        sm.addItem(item("About brüklin", #selector(showAbout)))
        settings.submenu = sm
        menu.addItem(settings)

        menu.addItem(item("Quit brüklin (restores sleep)", #selector(quit), key: "q"))
        statusItem.menu = menu
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    private func label(_ title: String) -> NSMenuItem {
        let i = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        i.isEnabled = false
        return i
    }

    // MARK: - Actions

    @objc private func toggle() { set(!enabled, until: nil) }

    @objc private func enableFor(_ sender: NSMenuItem) {
        set(true, until: Date().addingTimeInterval(TimeInterval(sender.tag * 3600)))
    }

    @objc private func toggleLowBattery() { autoOffOnLowBattery.toggle(); refresh() }

    @objc private func toggleLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            alert("Couldn't change Open at Login", "Move brüklin to your Applications folder and try again.\n\n\(error.localizedDescription)")
        }
        refresh()
    }

    @objc private func setupPasswordless() {
        if Power.passwordlessInstalled() { return }
        if Power.installPasswordless() {
            alert("All set", "brüklin can now switch sleep on and off without asking for your password.")
        }
        refresh()
    }

    @objc private func removePasswordless() {
        _ = Power.removePasswordless()
        refresh()
    }

    @objc private func lockNow() { Power.lockScreen() }

    @objc private func openLockSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.Lock-Screen-Settings.extension")!)
    }

    @objc private func showAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: NSAttributedString(string: "No sleep till brüklin.\nKeeps your Mac awake with the lid closed, while the screen still locks.")
        ])
    }

    @objc private func quit() { NSApp.terminate(nil) }

    private func showWelcome() {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = "Welcome to brüklin"
        a.informativeText = """
        brüklin lives in your menu bar (the zzz icon, which turns into a bridge while it is on). \
        Turn it on and your Mac keeps running even with the lid closed. The screen still turns off and locks.

        Changing sleep needs administrator rights. brüklin can add a rule that lets it do just \
        that one thing without asking for your password each time. Otherwise it will ask whenever \
        you switch it on or off. You can set this up later from Settings in the menu.

        Tip: in Lock Screen settings, set "Require password" to Immediately.
        """
        a.addButton(withTitle: "Set Up (one password prompt)")
        a.addButton(withTitle: "Not Now").keyEquivalent = "\u{1b}"   // Esc cancels
        if a.runModal() == .alertFirstButtonReturn { setupPasswordless() }
    }

    private func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps: true)
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }

    private func set(_ on: Bool, until: Date?) {
        guard Power.setSleepDisabled(on) else { refresh(); return }
        enabled = on
        offTimer?.invalidate(); offTimer = nil; offAt = nil
        if on, let until {
            offAt = until
            offTimer = Timer.scheduledTimer(withTimeInterval: until.timeIntervalSinceNow, repeats: false) { [weak self] _ in
                self?.set(false, until: nil)
            }
        }
        updateLidWatcher()
        refresh()
    }

    // With sleep disabled, closing the lid no longer sleeps the Mac, so it would not
    // lock either. While brüklin is on, watch the lid and turn the display off
    // (which locks the screen) the moment it closes.
    private func updateLidWatcher() {
        lidTimer?.invalidate(); lidTimer = nil
        guard enabled else { return }
        lidWasClosed = Power.lidClosed()
        lidTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            let closed = Power.lidClosed()
            if closed && !self.lidWasClosed { Power.lockScreen() }
            self.lidWasClosed = closed
        }
    }

    private func checkBattery() {
        if enabled, autoOffOnLowBattery, let b = Power.battery(), !b.onAC, b.percent <= lowBatteryPercent {
            set(false, until: nil)
            let n = NSUserNotification()   // deprecated but needs no permission setup
            n.title = "brüklin turned off"
            n.informativeText = "Battery at \(b.percent)%. Normal sleep is back on."
            NSUserNotificationCenter.default.deliver(n)
        }
        refresh()
    }
}

// MARK: - System helpers

enum Power {
    static let sudoersPath = "/etc/sudoers.d/bruklin"

    @discardableResult
    static func run(_ path: String, _ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return (-1, "") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Runs a shell command as root after a standard macOS admin password prompt.
    static func runAsAdmin(_ command: String) -> Bool {
        let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        var err: NSDictionary?
        NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?.executeAndReturnError(&err)
        return err == nil
    }

    static func setSleepDisabled(_ on: Bool) -> Bool {
        let value = on ? "1" : "0"
        if run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", value]).status == 0 { return true }
        return runAsAdmin("/usr/bin/pmset -a disablesleep \(value)")
    }

    static func passwordlessInstalled() -> Bool { FileManager.default.fileExists(atPath: sudoersPath) }

    /// Adds a sudoers rule allowing only `pmset -a disablesleep 0|1` without a password.
    static func installPasswordless() -> Bool {
        let user = NSUserName()
        guard user.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil else { return false }
        let rule = "\(user) ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 1, /usr/bin/pmset -a disablesleep 0"
        let tmp = "/tmp/bruklin-sudoers-\(UUID().uuidString)"
        let cmd = "printf '%s\\n' '\(rule)' > \(tmp) && /usr/sbin/visudo -cf \(tmp) && " +
                  "/usr/bin/install -m 0440 -o root -g wheel \(tmp) \(sudoersPath); rc=$?; rm -f \(tmp); exit $rc"
        return runAsAdmin(cmd)
    }

    static func removePasswordless() -> Bool { runAsAdmin("rm -f \(sudoersPath)") }

    static func sleepCurrentlyDisabled() -> Bool {
        // `pmset -g` prints a line like "SleepDisabled		1"
        value(for: "SleepDisabled") == "1"
    }

    /// The "displaysleep" value from `pmset -g` for the active power source, in minutes.
    static func displaySleepMinutes() -> Int? { value(for: "displaysleep").flatMap { Int($0) } }

    private static func value(for key: String) -> String? {
        for line in run("/usr/bin/pmset", ["-g"]).output.split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
            if parts.first.map(String.init) == key, parts.count > 1 { return String(parts[1]) }
        }
        return nil
    }

    /// Turns the display off right away. With "Require password immediately" set in
    /// Lock Screen settings, this locks the Mac. The system keeps running.
    static func lockScreen() { run("/usr/bin/pmset", ["displaysleepnow"]) }

    static func lidClosed() -> Bool {
        run("/usr/sbin/ioreg", ["-r", "-k", "AppleClamshellState", "-d", "1"]).output
            .contains("\"AppleClamshellState\" = Yes")
    }

    static func battery() -> (percent: Int, onAC: Bool)? {
        let out = run("/usr/bin/pmset", ["-g", "batt"]).output
        guard let r = out.range(of: #"(\d+)%"#, options: .regularExpression),
              let pct = Int(out[r].dropLast()) else { return nil }   // desktops have no battery
        return (pct, out.contains("AC Power"))
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
