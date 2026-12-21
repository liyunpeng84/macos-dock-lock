# How DockLanes works

## Map first

The map, preview, report and protection use the same [geometry](../Sources/Layout.swift). All coordinates are Quartz logical points. The global origin is the upper left of the main display, with positive Y downward. Other displays can have negative coordinates. Each report range is measured from that panel's left edge. The final landing point is global.

For each bottom edge, the planner collects the endpoints where a lower screen meets it. Between consecutive endpoints the answer to “can the pointer cross here?” is constant. The crossing intervals stay open. All other intervals are ledges. Half-open ranges give each boundary column a single owner.

The longest ledge on the target supplies the return point. We require 32 points so the midpoint sits away from a corner. This is an app policy and may not be enough on every setup. If no ledge qualifies, the guard remains off.

The preview tries aligning one panel horizontally with an endpoint plus or minus that clearance. It evaluates each candidate again using the same partition. It rejects overlaps, corner-only connections that would isolate a panel, and shifts that cannot produce a landing. It chooses the smallest absolute shift among the candidates it tried. It never applies the change. Multiple simultaneous shifts, macOS snapping and physical constraints are outside this model.

## Permission boundaries

- **The map and report** read display geometry, Dock orientation and the separate Spaces setting. Display names are shown locally. Choosing a specific monitor stores its macOS display UUID in local preferences. The report omits names and identifiers. It still reveals screen dimensions and relative positions. The app writes to the clipboard only when you choose Copy layout.
- **Protect edges** requests Accessibility. macOS grants a broader capability than the filter uses. The filter subscribes to plain mouse movement. Automatic return also observes drags at protected edges without modifying them. At a protected ledge it changes Y to the second-to-last integer coordinate. There is no continuous position timer. It leaves X and mouse deltas alone. Option bypasses the filter.
- **Return** locates the Dock icon list using Accessibility. It checks elapsed time since recent input, including key presses, without reading typed text. A return sends only mouse-move events. The pointer may move visibly, and an interrupted attempt may not restore the original position. A user taking over has priority.
- **Automatic return** is opt-in. After launch, wake, unlock or a layout change, checks at roughly 1, 3, 8 and 16 seconds cover late display changes. A new layout or session refresh replaces the sequence. Space changes and protected edge touches share any pending check or start a short check that stops on confirmation. While input is active, checks skip the display scan and Dock lookup. Busy or inconclusive checks can retry for about a minute (nine scheduled checks total). Local system logs record the trigger, return outcome and exhausted sequences without coordinates, key contents or display identifiers. Automatic moves are limited to three per minute. No background polling continues after the sequence.
- **Launch at login** uses Apple's SMAppService when you turn it on. DockLanes does not modify Dock preferences, change the main display, restart the Dock, disable system protections, or include networking, telemetry or automatic updates.

## Signing and troubleshooting

macOS can use an app's **designated requirement** to recognize updates. A matching bundle ID alone does not establish continuity. See Apple's [TN3127](https://developer.apple.com/documentation/technotes/tn3127-inside-code-signing-requirements/) and [distribution signing guide](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac).

The default local build uses an ad hoc signature. The requirement can identify one exact build by its code hash. The installer checks the current signature and a fingerprint of the source, target architecture, icon generator, build script, Info.plist and signing choice. If the inputs match, it leaves the installed copy alone. A changed ad hoc build may require a new approval.

If the switch is already on, check that you are running the installed copy. Quit duplicate copies, remove only the stale DockLanes entry from the relevant privacy list, then add the installed app and authorize it. Reopen the app and choose Recheck. The installer never resets permissions.

For an installed copy in `~/Applications`, run `./build.sh preflight /absolute/path/to/DockLanes.app` on an extracted or mounted update. Set `INSTALL_DIR=/Applications` for a shared installation. This compares the candidate with the installed designated requirement without reading the privacy database. It does not authenticate the publisher of an ad hoc download. Verify the download separately. Finder replacements do not invoke this check.

Source installs stop before replacement on a mismatch. Only when intentionally switching identities and prepared to authorize again, use `ALLOW_SIGNING_CHANGE=1 SIGN_IDENTITY="your signing identity" ./build.sh install`. Keep the same identity for subsequent updates. The override never changes privacy permissions.

Developers with a signing identity can reuse it across versions. List identities first and supply the exact name or fingerprint. Keep the bundle identifier and signing team consistent.

```sh
security find-identity -v -p codesigning
SIGN_IDENTITY="your signing identity" ./build.sh install
codesign -d -r- "$HOME/Applications/DockLanes.app"
```

Signing cannot guarantee that macOS will retain every permission. The app still needs the user's explicit Accessibility approval for edge protection.

## Packaging a release

Run `./build.sh package` to test the layout engine and produce separate arm64 and x86_64 builds in `dist/`. Each architecture gets an ad hoc signed app in an unnotarized DMG and ZIP. Verify all four files with `shasum -a 256 -c SHA256SUMS.txt` in a directory containing the complete set.

The [workflow](../.github/workflows/build.yml) mounts each DMG and extracts each ZIP on its matching runner. It checks the architecture, signature and bundled layout report. Test jobs have read-only access. A push of a version tag such as `v0.2.0-beta.2` publishes the checked packages and checksum manifest as a GitHub prerelease after both native jobs pass. Only this beta job has contents write permission. Update the version, build number, guide links and [release notes](beta.md) before tagging.

For a Developer ID release, use a trusted Mac. Follow Apple's [certificate instructions](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/) for **Developer ID Application**. The signing certificate and its matching private key must both be available in the keychain. A DMG uses the application identity. A Developer ID Installer certificate is for a signed flat PKG.

Store [notarization credentials](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow/) interactively in the keychain. Keep passwords and private keys out of the repository, build logs and shell history.

```sh
xcrun notarytool store-credentials DockLanes
security find-identity -v -p codesigning
SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)" NOTARY_PROFILE=DockLanes ./build.sh notarize
```

This path requires a Developer ID signature and timestamps. For each architecture, it submits the signed image to Apple, staples and validates the ticket, and checks Gatekeeper before copying the final image and checksum to `dist/`. If any step fails, stop and inspect the failure. Only publish the exact image you verified. For a single release download, compare the output of `shasum -a 256 <filename>` with the matching line in SHA256SUMS.txt. A checksum detects mismatched bytes and does not establish publisher identity.

## Testing

`./build.sh test` checks overlapping, disconnected, fully covered, offset and multi-neighbour cases, same-name displays, missing targets, negative origins, fractional positions and modifier bypass. It checks 144,640 sample coordinates against a separate point-by-point rule, exercises in-memory events, and builds and verifies the app. No accessibility grant is required for the test suite.

For a manual test, first use the map without protection. Check that the pointer crosses every blue stretch. Enable protection, move down and diagonally against the amber stretches, and slide horizontally. Check Option, clicks, drags and scrolling. With automatic return off, use Option to summon the Dock elsewhere. Select Return Dock now and let the pointer rest. Disconnect the target and confirm standby. Reconnect it, enable automatic return if desired, and test sleep and unlock. Test reports for hardware combinations are welcome.

### Live replay

**These commands move the real pointer.** Run one at a time with one copy of DockLanes protecting the selected display, the Dock already there, and other Dock guards closed. The test process needs existing Accessibility and event access. Neither the default tests nor CI run this mode.

```sh
./build.sh test --live
./build.sh test --live --stress
```

The test uses the saved target and the current layout. It picks the widest protected edge per secondary display and skips paths too close to corners or crossings. Normal and stress runs send 90 and 293 moves per eligible display. They cover horizontal movement, shallow and steep diagonals, and leaving the edge. A temporary read-only observer checks each tagged event after filtering, since delivery can take longer than a fixed sampling interval.

Leave the mouse and keyboard idle. The test stops on interference or an unexpected position and only attempts to restore the pointer when it still controls the last position. It sends no clicks or keystrokes. The same paths run in memory on a synthetic four-screen layout in `./build.sh test`.

## Related projects

DockLanes grew out of a personal tool for a laptop below an external display. Several earlier tools address the same problem. We reviewed their behavior and implementation choices. These links credit prior work, not dependencies. No third-party app code, artwork or packages are bundled.

- [DockAnchor](https://github.com/bwya77/DockAnchor/blob/9b713c962acf054f045e071a6dc0ad3a563bd33a/DockAnchor/DockMonitor.swift) explores Dock relocation, wake notifications and hot corners.
- [DockPin](https://github.com/metikadriuu/DockPin/blob/bd5d63d1eebd509c6b9a2b42e2476de471fba34d/src/DockPinner.swift) and [Dock Lock](https://github.com/upipibi/dock-lock/blob/2ce9b043a1f85c417437cf790fada3a45773b8bc/Sources/DockLock/EventTapManager.swift) account for neighbouring screens when filtering pointer events.
- [DockKeeper](https://github.com/blamechris/DockKeeper/blob/6066523b4dcf57360add614bd7c4f15f6b79f9db/Sources/DockKeeperCore/Display/BottomDockGuard.swift) handles partially blocked edges and offers [recovery logic](https://github.com/blamechris/DockKeeper/blob/6066523b4dcf57360add614bd7c4f15f6b79f9db/Sources/DockKeeperCore/Recovery/RecoveryMachine.swift).
- [ubu](https://github.com/fluxscale/ubu), [macos-sticky-dock](https://github.com/daveshanker/macos-sticky-dock) and [RuntianWu's DockAnchor](https://github.com/RuntianWu/DockAnchor) illustrate different ways to handle edge pressure.
- [DockDoor issue 1334](https://github.com/ejbills/DockDoor/issues/1334) describes a vertically stacked layout that motivates testing screen passages explicitly.

The focus here is a permission-free visual explanation, a checked rearrangement preview when the target is covered, and a shareable text report using the same geometry as the guard.
