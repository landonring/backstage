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

1. Hold **⌘ and drag the eye** so it sits just to the right of the icons you want hidden. Everything to its left goes backstage.
2. Click the **eye** — everything to its left leaves the visible bar.
3. Click it again and the whole cast comes back on.

Right-click the eye for Show / Hide, "Collapse again after 10 seconds", the instructions window, and Quit.

## How it works

macOS has no API to hide another app's menu bar item, so this uses the geometry trick that Hidden Bar and Bartender rely on:

```
… your chosen icons …  │ 👁
```

That is two status items, not one: a thin **divider** and the **eye**. Only the divider stretches. It grows to twice the width of your widest display (bounded at macOS's 10,000pt status-item limit), which pushes every item to its left out of the visible bar; expanding shrink-wraps it back. The length is recomputed when displays change, so plugging into a wider monitor doesn't leak hidden icons back into view.

The eye is a separate item that is only ever its natural 24pt wide, so it is never resized, never reflowed, and never carries the inflated geometry. Collapsing hides everything left of the divider and leaves the eye exactly where it was — the control cannot hide itself, because it is not the thing being stretched.

Which of the two ends up where is decided by creation order, not by coordinates: **the system inserts a new status item to the left of the ones already there.** The eye is therefore created first and the divider second, which puts the divider on the eye's left. (Creating them the other way round parked the divider to the eye's right, so collapsing would have pushed the eye off the bar instead.) Status items have no "move to x" API, so on launch the app measures both windows and rebuilds them in order if the layout came out wrong.

Two further details that took measurement to find. A status item grows leftward — its right edge never moves — but the frame read immediately after setting the length is transient; the system reflows about a second later, so the geometry is re-checked once things settle. And items carry an autosave name: an inflated item saved its 5,000pt geometry as its own preferred position and stayed parked off the left edge of the screen even after expanding. The eye is deliberately rebuilt *without* a saved position if its window ever leaves the screen.

## Good to know

- Newly launched apps insert their icon in the far-left slot, which is inside the hidden section — new icons start hidden. ⌘-drag the eye to reposition where the hidden zone begins.
- Apple's own items (Control Center, clock) can't be moved or hidden by any app.
- The divider marks where the hidden section begins. To hide a different set of icons, ⌘-drag the eye (the divider follows it) until the line sits where you want the cut.
- If the divider ends up to the right of the eye, Backstage refuses to collapse and says so, rather than pushing its own control off the bar. ⌘-drag the eye back to the left of the line.
- The collapsed state is deliberately *not* remembered: Backstage always launches expanded, so a visible control is always one relaunch away. A once-a-second health check also recreates the eye item if its window ever leaves the screen.
- Diagnostics go to `~/Library/Logs/Backstage.log` (item geometry on launch, on each collapse/expand, and on any repair) if you ever need to see what the bar is doing.

## Layout

| Path | Purpose |
|---|---|
| `Sources/Backstage/StatusBarController.swift` | The divider and eye status items, the hide/show geometry, and the health check |
| `Sources/Backstage/StatusItemArtwork.swift` | Draws the divider line and the eye glyph at their natural sizes |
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
