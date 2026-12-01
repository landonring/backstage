<img src="Resources/icon-1024.png" width="128" alt="Backstage icon">

# Backstage

**Your menu bar icons, waiting backstage.**

Hide the icons you don't need behind a divider. Click the eye and the whole cast comes back on.

macOS 13+. No dependencies, no helper app, no permissions to approve, no network access.

## Setup takes about 30 seconds

```bash
git clone https://github.com/landonring/backstage.git
cd backstage
./build.sh
cp -r "build/Backstage.app" /Applications/
open "/Applications/Backstage.app"
```

That's the whole install: no signing, no installer, no account, no Accessibility prompt, and the compile itself takes roughly 10 seconds. You need Xcode or the Command Line Tools (`xcode-select --install`).

The first launch opens a short instructions window.

## Hiding the icons you choose

1. Hold **⌘ and drag** each menu bar icon you want hidden to the **left of the thin divider line**.
2. Click the **eye** — everything left of the divider goes backstage, off the visible bar.
3. Click it again and the whole cast comes back on.

Right-click the eye for Show / Hide, "Collapse again after 10 seconds", the instructions window, and Quit.

## How it works

macOS has no API to hide another app's menu bar item, so this uses the geometry trick that Hidden Bar and Bartender rely on. Two status items sit in the bar:

```
… your chosen icons …  │ divider │  👁 eye
```

Collapsing stretches the divider to twice the width of your widest display (bounded at macOS's 10,000pt status-item limit), which pushes every item to its left out of the visible bar. Expanding shrink-wraps it back. The length is recomputed when displays change, so plugging into a wider monitor doesn't leak hidden icons back into view.

## Good to know

- Newly launched apps insert their icon in the far-left slot, which is inside the hidden section — new icons start hidden. ⌘-drag the divider itself to reposition where the hidden zone begins.
- Apple's own items (Control Center, clock) can't be moved or hidden by any app.
- If an icon doesn't disappear when you collapse, the divider is sitting to its left; ⌘-drag the divider rightward past that icon.
- The app stores its state in `UserDefaults` and the divider's position via `autosaveName`, so it survives relaunches.

## Layout

| Path | Purpose |
|---|---|
| `Sources/Backstage/StatusBarController.swift` | The two menu bar items and the hide/show geometry |
| `Sources/Backstage/AppDelegate.swift` | App lifecycle and the instructions window |
| `Sources/Backstage/HelpView.swift` | The SwiftUI instructions/settings window |
| `Sources/Backstage/main.swift` | Accessory-mode entry point (no Dock icon) |
| `Resources/Info.plist` | Bundle metadata (`LSUIElement` = true) |
| `build.sh` | Release build + `.app` assembly |
| `Resources/AppIcon.icns` | App icon, wired up via `CFBundleIconFile` |
| `Resources/icon-1024.png` | Icon artwork used by this README |
| `Tools/make-icon.sh` | Rebuilds the icon from a square source image |
| `Tools/Squircle.swift` | Masks artwork into the macOS squircle icon grid |

Rebuild after changes with `./build.sh`.

Regenerate the icon with `Tools/make-icon.sh <path-to-square-image>`: it masks the
artwork into Apple's icon grid and writes both the `.icns` and the 1024px PNG.
Only the toolchain the app already needs is required.
