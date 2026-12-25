# Twinkle

A menu bar app that decorates your Mac for Christmas. Everything is drawn over
the desktop, and clicks pass straight through it.

**[Download Twinkle](https://github.com/RunnyBabbit23/twinkle/releases/latest)** for Apple
silicon Macs with macOS 13 or later. Open the zip and move Twinkle to your
Applications folder. It is signed and notarized by Apple.

- A string of lights under the menu bar, with a choice of bulbs, colors and effects
- Falling snow that slowly piles up on the Dock, until someone comes to clear it:
  a shoveler, a plow, or a snowmobiler who can't resist a jump
- A snowman who gets a new piece each time the Dock is cleared
- A garland, a tree, and Santa, who flies over every five minutes and drops gifts

Click the sparkles in the menu bar to change any of it, hide it for an hour, or
keep it out of full-screen apps.

## Build from source

Needs macOS 13 or later and Apple's Command Line Tools (`xcode-select --install`).
There is no Xcode project and nothing else to download.

    ./setup-signing.sh    # optional, once: see below
    ./build.sh            # builds, installs to /Applications and launches

`build.sh` replaces any Twinkle already in `/Applications`.

**Accessibility permission (optional).** Twinkle uses it only to read the Dock's
exact size and icon positions. Without it, the size is estimated, and the snow
can stop short of the Dock's ends. macOS ties the permission to the app's
signature. The download keeps it across updates. If you plan to rebuild and have
no Developer ID certificate, run `setup-signing.sh` first: it makes a local
signing identity in `.signing/`. Keep that folder private; git ignores it.

## Code

All in `Sources/`, using AppKit, Core Animation and SwiftUI.

- `AppDelegate`: menu, timers, screens. `OverlayWindowController`: one window per screen.
- `DockLocator`: finds the Dock. `DockDecor`: garland, tree, gifts, snowman.
- `SnowPile`: the snow on the Dock, cleared by `Shoveler`, `Plow` and `Snowmobile`.
- `SceneClock`: timers that stop while the screen is locked or asleep.
- `Settings`, `SettingsPanel`: your choices and the controls for them.

## License

[MIT](LICENSE)
