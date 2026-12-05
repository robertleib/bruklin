<p align="center"><img src="Icon/icon-1024.png" width="160" alt="brüklin icon: the words No Sleep Till"></p>

# brüklin

**No sleep till brüklin.** A tiny macOS menu bar app that keeps your Mac running with the lid closed, so long jobs keep going: builds, downloads, or a Claude Code session you're steering from your phone.

The Mac stays awake, but the screen still turns off and locks:

- 💤 → 🌉 Click the menu bar icon and choose **No Sleep till brüklin**, or **Stay Awake For…** 1–8 hours.
- 🔒 Closing the lid while brüklin is on turns the screen off and locks it. Your usual screen saver, display sleep and lock settings still apply with the lid open.
- 🔋 Turns itself off below 15% battery when you're not plugged in (you can change this in Settings).
- 🚪 Quitting brüklin always restores normal sleep.

Works on macOS 11 Big Sur and later, on Apple Silicon and Intel Macs.

## Install

1. Download `bruklin.zip` from Releases, unzip it, and drag **brüklin** into **Applications**.
2. Open it. If macOS says it can't verify the developer, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. (This happens because the app isn't notarized by Apple.)
3. In the welcome window, choose **Set Up**. You enter your password once, and after that brüklin can switch sleep on and off without asking again. Prefer not to? Choose **Not Now**, and it will ask for your password each time.
4. Recommended: **System Settings → Lock Screen → Require password after screen saver begins or display is turned off → Immediately**.
5. Optional: **Settings → Open at Login** in brüklin's menu.

## Using it with Claude Code from your phone

1. Turn brüklin on.
2. Start a Remote Control session on your Mac: turn on Remote Control in the Claude desktop app (**Settings → Claude Code → Remote Control**), or run `claude remote-control` in your project folder.
3. Close the lid. The session appears in the Claude app on your phone and keeps working over Wi‑Fi or your phone's hotspot.

## Good to know

- **Heat:** a closed laptop that's working hard cools less well. Don't leave it running heavy work in a padded bag.
- **How it works:** brüklin runs `pmset -a disablesleep 1`, which stops macOS from sleeping, even on lid close. The optional passwordless setup adds `/etc/sudoers.d/bruklin`, which lets your user run only `pmset -a disablesleep 0` and `pmset -a disablesleep 1`, and nothing else.
- **If something goes wrong** and the Mac won't sleep, run `sudo pmset -a disablesleep 0`.

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`). brüklin is a Swift package: the logic lives in `Sources/BruklinCore` and the menu bar UI in `Sources/Bruklin`.

```sh
swift test               # run the unit tests
./scripts/install.sh     # build and copy to /Applications
./scripts/build.sh       # just build: build/brüklin.app and build/bruklin.zip
./scripts/uninstall.sh   # remove the app and sudoers rule, restore sleep
```

See [docs/TESTING.md](docs/TESTING.md) for what the tests cover and the checklist to run by hand before a release.

The app icon lives in `Icon/`: edit `icon.svg`, then export it as `icon-1024.png` and rebuild `Bruklin.icns` (for example with `iconutil` on a Mac).

To share builds without the Gatekeeper prompt, sign and notarize them with an Apple Developer account. See the comments at the top of `scripts/build.sh`.

## License

MIT. See [LICENSE](LICENSE).

The name (say it "Brooklyn") is a nod to the Beastie Boys song "No Sleep till Brooklyn." This project isn't affiliated with or endorsed by the band.
