<p align="center"><img src="docs/icon.png" width="88" alt=""></p>

# DockLanes · Keep the macOS Dock on one monitor

[Download beta](#install) · [简体中文](README.zh-CN.md) · [How it works](docs/design.md) · [MIT license](LICENSE)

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

**Requires macOS 13 or later.** Check the chip or processor in Apple menu → About This Mac and choose one file.

| Your Mac | Disk image | Archive |
| --- | --- | --- |
| Apple silicon (M series) | [arm64 DMG](https://github.com/liyunpeng84/macos-dock-lock/releases/download/v0.2.0-beta.4/DockLanes-0.2.0-arm64-unnotarized.dmg) | [arm64 ZIP](https://github.com/liyunpeng84/macos-dock-lock/releases/download/v0.2.0-beta.4/DockLanes-0.2.0-arm64-unnotarized.zip) |
| Intel | [x86_64 DMG](https://github.com/liyunpeng84/macos-dock-lock/releases/download/v0.2.0-beta.4/DockLanes-0.2.0-x86_64-unnotarized.dmg) | [x86_64 ZIP](https://github.com/liyunpeng84/macos-dock-lock/releases/download/v0.2.0-beta.4/DockLanes-0.2.0-x86_64-unnotarized.zip) |

For ZIP downloads, extract DockLanes and move it to Applications. [Release notes and SHA-256 checksums](https://github.com/liyunpeng84/macos-dock-lock/releases/tag/v0.2.0-beta.4)

You don't need an Apple developer account or certificate. This beta uses an ad hoc signature. Apple has not verified the publisher or notarized the app.

### First launch

1. Open the DMG, drag **DockLanes** to **Applications**, eject the disk image and double-click the installed app. If you see the map, skip to the next section.
2. If macOS says it cannot verify the developer or check for malicious software, dismiss the alert. Only if you trust the copy from this project, go to **Apple menu → System Settings → Privacy & Security** and scroll down to **Security**.
3. Find the message naming **DockLanes**, click **Open Anyway**, authenticate if asked and confirm **Open**. This is usually a one-time step for that copy.

Missing button? Try opening the installed app first. The button is available for about an hour after an attempt. Managed Macs may restrict it. **Stop if macOS says the file is damaged, contains malware or will harm your computer.** Leave Gatekeeper enabled. No Terminal commands are needed. See [Apple's safety guidance](https://support.apple.com/en-us/102445) and [when Open Anyway appears](https://support.apple.com/en-us/guide/mac-help/mh40616/mac).

### Enable edge protection

**Open Anyway** only lets the app launch. The map works without further permission. To prevent accidental Dock moves, follow these steps.

1. Quit other Dock guards, select a display on the map and turn on **Protect edges**.
2. In System Settings, turn on **DockLanes** and authenticate if asked. If the panel didn't open, click **Open permission settings** or go to **System Settings → Privacy & Security → Accessibility**. Some versions call it **Device Control and Data Access**.
3. Look for **Protecting** in the upper-right corner of DockLanes. If it still says **Permission needed**, choose **Recheck** or quit and reopen. For **Standby**, read the reason below the map.
4. Optionally enable **Return Dock when idle** and **Launch at login**. You can reopen the window from the menu bar.

### Build from source

Use recent Xcode Command Line Tools (`xcode-select --install`). There are no package dependencies.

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
3. Hold **Option** to reach a protected edge, including a hot corner. Clicks, drag coordinates and scrolling stay unchanged. Pause or quit from the menu bar.
4. Optional **Return Dock now** and automatic return can briefly move an idle pointer to the green dot. The app checks the Dock's location first, never clicks, and stops if you take over. Automatic return is off by default. It rechecks on launch, wake, unlock, display and Space changes, and after moving or dragging against a protected edge. Repeated touches share one check sequence. Busy checks back off and stop within about a minute.

### Compatibility and limits

- Use extended displays, a **bottom** Dock, and **Displays have separate Spaces**. Side Docks, single displays, mirroring, ambiguous targets and fully covered edges put protection on standby.
- The map handles side-by-side, staggered, portrait and stacked displays, including multiple openings under one screen. A 32-point minimum is a conservative choice for this app. A suggested shift is one feasible candidate, not a guaranteed macOS threshold or an exhaustive solution.
- Auto-hide, full-screen Spaces, hot corners, display adapters and other pointer utilities can affect behavior. If the Dock position cannot be determined, return is skipped. Run only one Dock guard at a time.
- The app has no network client or analytics. It stores its choices locally. It watches mouse movement while protecting and also observes drags when automatic return is on. It uses Accessibility to locate the Dock during return. Details are in [Design and privacy](docs/design.md).

## Update or remove

Before replacing an authorized copy, run `./build.sh preflight /Volumes/DockLanes/DockLanes.app` from the repository with the DMG mounted. This checks signing continuity without stopping the app. Finder drag-and-drop skips this check. Source installs keep the current copy if continuity cannot be verified. [Signing options](docs/design.md#signing-and-troubleshooting)

Quit DockLanes, then replace the installed app with the one from the new DMG. For a source build, run `git pull --ff-only` and repeat the install and open commands. Keep a single installed copy. A new ad hoc build can require fresh approval. See [Signing and troubleshooting](docs/design.md#signing-and-troubleshooting) if the switch is on but protection is inactive.

To uninstall, turn off **Launch at login**, quit from the menu bar, delete DockLanes from `/Applications` or `~/Applications`, and remove it from the permission list.

## Contribute

Run `./build.sh test` to check the geometry, motion filter and signed app build. The default tests replay a four-display layout in memory and never move your pointer. The [optional live replay](docs/design.md#live-replay) moves the real pointer to test a running copy of DockLanes.

For an unusual setup, [open an issue](https://github.com/liyunpeng84/macos-dock-lock/issues/new) with the macOS version and a reviewed layout report. You can omit screen dimensions if you prefer. Avoid sharing private screenshots or serial numbers.

[Design notes and related projects](docs/design.md#related-projects) · [MIT](LICENSE). Use, modify, redistribute or sell copies with the license notice included.
