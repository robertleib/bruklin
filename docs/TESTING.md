# Testing brüklin

## Automated

```sh
swift test                         # unit tests for BruklinCore
swift test --enable-code-coverage  # same, with coverage data in .build/debug/codecov
./scripts/build.sh                 # unsigned universal app in build/
```

GitHub Actions runs all three on every push to `main` and every pull request (`.github/workflows/test.yml`). It never signs or notarizes; there are no signing secrets in CI.

What the unit tests cover, in `Tests/BruklinCoreTests`:

- **Parsing** `pmset -g`, `pmset -g batt` and `ioreg` output. The fixtures in `Fixtures/` include output captured on an Apple Silicon MacBook Pro plus hand-written variants for Intel Macs, desktops without a battery, a UPS, missing keys and odd spacing.
- **The sudoers rule**: the exact rule and install command, user name validation, and a `visudo -c` check that the rule is valid syntax.
- **AppleScript escaping** for the admin prompt, including compiling the real install command.
- **The state machine** (`SleepController`): on/off, timed sessions with a fake clock, low-battery auto-off, one lock per lid close, startup sync, failed system changes and quitting.

The app target (`Sources/Bruklin`) is the AppKit menu and has no unit tests. Check it by hand with the list below.

## By hand, before a release

Use the signed build from `/Applications`, not the copy in `build/`.

**Install and first launch**
- [ ] Opening a freshly downloaded build shows no Gatekeeper warning. (`spctl -a -vv "/Applications/brüklin.app"` says `source=Notarized Developer ID`.)
- [ ] The welcome window appears once. **Not Now** and Esc both close it. To see it again: `defaults delete com.robertleib.bruklin welcomed`.
- [ ] The menu bar shows the zzz icon when off and the bridge when on, in both light and dark menu bars.

**Admin prompt and passwordless setup**
- [ ] **Set Up** shows the macOS admin prompt. After it, `/etc/sudoers.d/bruklin` exists and is owned by root with mode 0440 (`ls -l /etc/sudoers.d/bruklin`).
- [ ] Cancelling the prompt leaves brüklin off and shows no error.
- [ ] With the rule installed, turning on and off asks for no password.
- [ ] **Settings → Remove Passwordless Toggle** deletes the file; turning on then asks for a password.

**Staying awake**
- [ ] On: `pmset -g | grep SleepDisabled` shows `1`. Off: `0`.
- [ ] **Stay Awake For… 1 hour**: the menu shows the end time and brüklin turns itself off at that time.
- [ ] **Quit** restores sleep (`SleepDisabled 0`).

**Lid closed, on battery**
- [ ] Unplug. Turn brüklin on. Run `while true; do date >> ~/awake.log; sleep 10; done` in Terminal.
- [ ] Close the lid for 5 minutes, then open it. The screen is locked and `tail ~/awake.log` shows no gap longer than about 10 seconds.
- [ ] With "Require password" set to Immediately, closing the lid locks the screen. **Lock Screen Now** in the menu does too.

**Low battery** (takes a while; do it when the battery is already near 15%)
- [ ] With **Turn Off Below 15% Battery** checked and unplugged, brüklin turns off within a minute of reaching 15% and shows a notification.
- [ ] Plugged in at 15% or below, it stays on.
- [ ] With the setting unchecked, it stays on.

**Open at Login** (macOS 13 and later)
- [ ] Turning it on adds brüklin under **System Settings → General → Login Items**, and brüklin starts after logging out and back in.
- [ ] If sleep was disabled when the Mac restarted, brüklin starts showing "on" (it reads the real state).

**Homebrew**
- [ ] `brew install --cask robertleib/tap/bruklin` installs to `/Applications` and the app opens without a warning.
- [ ] `brew uninstall --cask bruklin` removes it.
