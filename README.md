<p align="center"><img src="docs/icon.png" width="88" alt=""></p>

# DockLanes · Keep the macOS Dock on one monitor

[简体中文](README.zh-CN.md) · [Install](#install) · [How it works](docs/design.md) · [MIT license](LICENSE)

**Does your Dock jump to the MacBook below your external display?** DockLanes is a Mac menu bar app for a bottom Dock. Pick a monitor, see which parts of its bottom edge you can actually reach, and keep the pointer free to cross between displays.

**Try the layout map before granting Accessibility.** DockLanes can show you where to push down or suggest a small change to your arrangement. If that solves the problem, you can leave protection off.

<p align="center"><img src="docs/layout.png" width="570" alt="Three displays with a green Dock landing on the upper monitor, a blue dashed crossing to the laptop and amber edges on the other screens."></p>

## Why the middle sometimes fails

If you push straight down in the middle of the top display, your pointer may simply enter the laptop below. Look for the **green dot** over a free stretch of edge. The blue dashed line stays open for crossing. With protection enabled, moving against an amber edge stops one logical point short of the last pointer row. Horizontal motion is preserved.

If the lower screen covers the entire edge, DockLanes can preview a sideways shift. In this example, moving display #2 right by 32 points creates a landing at the left of #1.

| Current layout | Proposed layout |
| --- | --- |
| ![The lower screen covers the full bottom edge.](docs/covered.png) | ![Preview of a 32-point shift, with a new landing at the left.](docs/preview.png) |

The suggestion is a local calculation. DockLanes never rearranges displays. If you like the preview, make the change yourself in **System Settings → Displays → Arrange**, then choose **Recheck**. macOS may snap screens to a slightly different offset.

## Install

Requires macOS 13 or newer and recent Xcode Command Line Tools. Run `xcode-select --install` if you need the tools. The first release builds locally for your Mac, with no package dependencies. There is no prebuilt, notarized download.

```sh
git clone https://github.com/liyunpeng84/macos-dock-lock.git
cd macos-dock-lock
./build.sh install
open "$HOME/Applications/DockLanes.app"
```

Prefer a text report without installing? From the source directory, run `./build.sh check`. This reads your current screen layout. It does not enable protection, send input, or ask for Accessibility. The report uses numbered displays and logical points. **Copy layout** in the app copies the same kind of report.

## Use it

1. Click a display in the map or choose **Follow main display**. A specific selection follows its display identifier, even when two panels have the same name.
2. If the Dock is on another screen, push down at the green dot first. **Protect edges** prevents accidental moves. It does not force an immediate relocation.
3. To turn on protection, enable **DockLanes** in **System Settings → Privacy & Security → Accessibility**. Some macOS versions call this **Device Control and Data Access**. Choose **Recheck** if needed.
4. Hold **Option** to reach a protected edge, including a hot corner. Clicks, drags and scrolling are outside the mouse-move filter. Pause or quit from the menu bar.
5. Optional **Return Dock now** and automatic return can briefly move an idle pointer to the green dot. The app checks the Dock's location first, never clicks, and stops if you take over. Automatic return is off by default. It rechecks on launch, wake, unlock and display changes.

### Compatibility and limits

- Use extended displays, a **bottom** Dock, and **Displays have separate Spaces**. Side Docks, single displays, mirroring, ambiguous targets and fully covered edges put protection on standby.
- The map handles side-by-side, staggered, portrait and stacked displays, including multiple openings under one screen. A 32-point minimum is a conservative choice for this app. A suggested shift is one feasible candidate, not a guaranteed macOS threshold or an exhaustive solution.
- Auto-hide, full-screen Spaces, hot corners, display adapters and other pointer utilities can affect behavior. If the Dock position cannot be determined, return is skipped. Run only one Dock guard at a time.
- The app has no network client or analytics. It stores its choices locally. It listens only for mouse movement while protecting and uses Accessibility to locate the Dock during return. Details are in [Design and privacy](docs/design.md).

## Update or remove

Quit DockLanes, run `git pull --ff-only`, then repeat the install and open commands. An unchanged build keeps its signature. A changed, locally signed build may require renewed approval. See [Signing and troubleshooting](docs/design.md#signing-and-troubleshooting) if the switch is on but protection is inactive.

To uninstall, turn off **Launch at login**, quit from the menu bar, delete `~/Applications/DockLanes.app`, and remove DockLanes from the permission list.

## Contribute

Run `./build.sh test` to check the geometry, motion filter and signed app build. The tests do not post pointer events. For an unusual setup, [open an issue](https://github.com/liyunpeng84/macos-dock-lock/issues/new) with the macOS version and a reviewed layout report. You can omit screen dimensions if you prefer. Avoid sharing private screenshots or serial numbers.

[Design notes and related projects](docs/design.md#related-projects) · [MIT](LICENSE). Use, modify, redistribute or sell copies with the license notice included.
