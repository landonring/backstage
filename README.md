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

The thin line is drawn inside that same item, just left of the eye, so it always marks where the hidden section begins: dragging moves the pair together, and a stretched item cannot push a marker that lives inside it off the bar.

Collapsing stretches the eye's own status item to twice the width of your widest display (bounded at macOS's 10,000pt status-item limit), which pushes every item to its left out of the visible bar. Expanding shrink-wraps it back. The length is recomputed when displays change, so plugging into a wider monitor doesn't leak hidden icons back into view.

A status item grows leftward — its right edge never moves — and the eye's glyph is drawn against that edge (`StatusItemArtwork`). That is why the control can't hide itself: wherever you drag the eye, collapsing leaves it in exactly the same place.

One subtlety worth knowing if you read the code: macOS clamps the requested length (5,120 becomes 5,000 on a 2,560pt display), and artwork is drawn from its leading edge. Artwork sized to the *requested* length therefore has its glyph clipped off the end of the button — which is exactly how the eye could vanish. The collapsed artwork is rebuilt from the button's actual width once layout settles.

## Good to know

- Newly launched apps insert their icon in the far-left slot, which is inside the hidden section — new icons start hidden. ⌘-drag the eye to reposition where the hidden zone begins.
- Apple's own items (Control Center, clock) can't be moved or hidden by any app.
- If an icon doesn't disappear when you collapse, the eye is sitting to its left; ⌘-drag the eye rightward past that icon.
- The eye's position is remembered via `autosaveName`, so it stays where you put it. The collapsed state is deliberately *not* remembered: Backstage always launches expanded, so a visible control is always one relaunch away.

## Layout

| Path | Purpose |
|---|---|
| `Sources/Backstage/StatusBarController.swift` | The status item and the hide/show geometry |
| `Sources/Backstage/StatusItemArtwork.swift` | Pins the glyph to the item's right edge so the eye can't hide itself |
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
