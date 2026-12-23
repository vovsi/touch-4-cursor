<p align="center">
  <img src="docs/icon.png" width="160" alt="Touch4Cursor icon">
</p>

<h1 align="center">Touch4Cursor</h1>

A macOS menu bar app: press the trackpad with four fingers and the close, minimize and full screen buttons appear around the cursor. They act on the window under the cursor; the press itself never reaches the app.

Escape, a click elsewhere or moving the cursor away dismisses the buttons.

The menu is in English by default; Russian can be picked under Language.

## Install

Requires macOS 14+ and Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh --install
```

On first launch grant **Accessibility** access (System Settings → Privacy & Security → Accessibility).

The build is signed with the first code signing identity found (override with `T4C_SIGN_IDENTITY`). Without one it is signed ad-hoc, and access has to be granted again after every rebuild.

## Notes

- The icon is drawn by `scripts/make-icon.swift`. To rebuild it: `swift scripts/make-icon.swift build/AppIcon.iconset && iconutil -c icns build/AppIcon.iconset -o Resources/AppIcon.icns`.
- The buttons are the system's own title bar buttons, so they follow the look of the running macOS version. Size and distance from the cursor are constants in `MenuView` (`Sources/ButtonMenu.swift`).
- Finger counting and the buttons' active look rely on private macOS APIs, so the app cannot be distributed through the App Store.
