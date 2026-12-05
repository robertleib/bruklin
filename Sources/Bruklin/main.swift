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

import BruklinCore
import Cocoa
import ServiceManagement

// The UI only: menu, alerts and timers. The logic lives in BruklinCore, which has tests.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var batteryTimer: Timer?
    private var tickTimer: Timer?

    private let defaults = UserDefaults.standard
    private let power = MacPower()
    private lazy var controller = SleepController(
        power: power,
        autoOffOnLowBattery: defaults.object(forKey: "autoOffLowBattery") as? Bool ?? true
    )
    private var enabled: Bool { controller.isEnabled }

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        controller.syncFromSystem()   // stay in sync with the real system state
        batteryTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.checkBattery()
        }
        // Ends timed sessions and locks the screen when the lid closes. Does nothing while off.
        tickTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self, self.controller.tick() == .timerExpired else { return }
            self.refresh()
        }
        refresh()
        if !defaults.bool(forKey: "welcomed") {
            defaults.set(true, forKey: "welcomed")
            DispatchQueue.main.async { self.showWelcome() }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.shutdown()   // never leave sleep disabled behind us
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
        let status = MenuText.status(enabled: enabled, offAt: controller.offAt) { date in
            let f = DateFormatter(); f.timeStyle = .short
            return f.string(from: date)
        }
        menu.addItem(label(status))
        if let batt = power.battery() {
            menu.addItem(label(MenuText.battery(batt)))
        }
        menu.addItem(.separator())

        menu.addItem(item(enabled ? "Let It Sleep" : "No Sleep till brüklin", #selector(toggle), key: "b"))
        if !enabled {
            let timed = NSMenuItem(title: "Stay Awake For…", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for hours in [1, 2, 4, 8] {
                let i = item(MenuText.stayAwakeFor(hours: hours), #selector(enableFor(_:)))
                i.tag = hours
                sub.addItem(i)
            }
            timed.submenu = sub
            menu.addItem(timed)
        }
        menu.addItem(.separator())

        menu.addItem(item("Lock Screen Now", #selector(lockNow)))
        menu.addItem(label("Tip: ⌃⌘Q locks from anywhere"))
        if let ds = power.displaySleepMinutes() {
            menu.addItem(label(MenuText.displaySleep(minutes: ds)))
        }
        menu.addItem(item("Lock Screen & Display Settings…", #selector(openLockSettings)))
        menu.addItem(.separator())

        let settings = NSMenuItem(title: "Settings", action: nil, keyEquivalent: "")
        let sm = NSMenu()
        let low = item("Turn Off Below \(controller.lowBatteryPercent)% Battery", #selector(toggleLowBattery))
        low.state = controller.autoOffOnLowBattery ? .on : .off
        sm.addItem(low)
        if #available(macOS 13.0, *) {
            let login = item("Open at Login", #selector(toggleLogin))
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
            sm.addItem(login)
        }
        let pw = item(power.passwordlessInstalled() ? "Passwordless Toggle: Installed ✓" : "Set Up Passwordless Toggle…",
                      #selector(setupPasswordless))
        sm.addItem(pw)
        if power.passwordlessInstalled() {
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

    @objc private func toggle() { controller.toggle(); refresh() }

    @objc private func enableFor(_ sender: NSMenuItem) {
        controller.enable(for: TimeInterval(sender.tag * 3600))
        refresh()
    }

    @objc private func toggleLowBattery() {
        controller.autoOffOnLowBattery.toggle()
        defaults.set(controller.autoOffOnLowBattery, forKey: "autoOffLowBattery")
        refresh()
    }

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
        if power.passwordlessInstalled() { return }
        if power.installPasswordless(for: NSUserName()) {
            alert("All set", "brüklin can now switch sleep on and off without asking for your password.")
        }
        refresh()
    }

    @objc private func removePasswordless() {
        _ = power.removePasswordless()
        refresh()
    }

    @objc private func lockNow() { power.lockScreen() }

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

    private func checkBattery() {
        if case .lowBatteryOff(let percent)? = controller.checkBattery() {
            let n = NSUserNotification()   // deprecated but needs no permission setup
            n.title = "brüklin turned off"
            n.informativeText = MenuText.lowBatteryOff(percent: percent)
            NSUserNotificationCenter.default.deliver(n)
        }
        refresh()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)   // menu bar only, no Dock icon
app.run()
