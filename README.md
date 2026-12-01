# Menu Bar Icon Hider

Hide the menu bar icons you don't need. One click on the eye brings them all back.

macOS 13+. No dependencies, no helper app, no permissions to approve, no network access.

## Setup takes about 30 seconds

```bash
git clone https://github.com/landonring/menu-bar-icon-hider.git
cd menu-bar-icon-hider
./build.sh
cp -r "build/Menu Bar Icon Hider.app" /Applications/
open "/Applications/Menu Bar Icon Hider.app"
```

That's the whole install: no signing, no installer, no account, no Accessibility prompt, and the compile itself takes roughly 10 seconds. You need Xcode or the Command Line Tools (`xcode-select --install`).

The first launch opens a short instructions window.

## Hiding the icons you choose

1. Hold **⌘ and drag** each menu bar icon you want hidden to the **left of the thin divider line**.
2. Click the **eye icon** — everything left of the divider slides off-screen.
3. Click it again and all of it comes back.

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
| `Sources/MenuBarIconHider/StatusBarController.swift` | The two menu bar items and the hide/show geometry |
| `Sources/MenuBarIconHider/AppDelegate.swift` | App lifecycle and the instructions window |
| `Sources/MenuBarIconHider/HelpView.swift` | The SwiftUI instructions/settings window |
| `Sources/MenuBarIconHider/main.swift` | Accessory-mode entry point (no Dock icon) |
| `Resources/Info.plist` | Bundle metadata (`LSUIElement` = true) |
| `build.sh` | Release build + `.app` assembly |

Rebuild after changes with `./build.sh`.
