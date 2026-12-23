# Building and testing

## Signing prerequisites

```sh
security find-identity -v -p codesigning | grep "Developer ID Application"
security find-identity -v | grep "Developer ID Installer"
xcrun notarytool store-credentials applebusinessonboard-notary
```

`store-credentials` needs an Apple ID and an app-specific password. Xcode's
account sign-in is not used by `notarytool`.

## Building

```sh
TEAM_ID="<TEAMID>" \
DEVELOPER_ID_APP="Developer ID Application: <name> (<TEAMID>)" \
DEVELOPER_ID_INSTALLER="Developer ID Installer: <name> (<TEAMID>)" \
NOTARY_PROFILE="applebusinessonboard-notary" \
Scripts/build-pkg.sh
```

Output: `dist/AppleBusinessOnboard-<version>.pkg`. The script deletes `build/` and
`dist/` before starting. It ends by reporting whether the package is stapled
and accepted by Gatekeeper. Without the signing variables it builds an
unsigned package.

Administrators copy the package's SHA-256 hash from the release notes into
the package record in Apple Business, so put it in the notes of every
release:

```sh
shasum -a 256 dist/AppleBusinessOnboard-<version>.pkg
```

The hash must be that of the final, stapled package as uploaded to the
release.

To notarize an existing package:

```sh
xcrun notarytool submit dist/AppleBusinessOnboard-<version>.pkg \
    --keychain-profile applebusinessonboard-notary --wait
xcrun stapler staple dist/AppleBusinessOnboard-<version>.pkg
```

Unit tests:

```sh
cd Packages/OnboardCore
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

## Testing on a device

1. In a device Blueprint in Apple Business, add the settings profile as a
   custom configuration, and the package under macOS Packages: the https URL
   of the release asset, its SHA-256 hash and the bundle identifier
   `be.jordythery.applebusinessonboard`.
2. On the package record, approve the login and background items with the
   service label prefix and the app bundle ID prefix
   `be.jordythery.applebusinessonboard`.
3. Add the test Mac to the Blueprint by serial number.
4. Erase the Mac and enroll it. Apple Business installs the package during
   Setup Assistant, within seconds of enrollment (7 to 17 seconds in two test
   enrollments), and the provisioning window covers the create-account pane.
   The package and the settings profile arrive within seconds of each other,
   in either order, so the window may briefly show "Waiting for the
   configuration profile…". This is not an error.

Apple Business does not hold Setup Assistant, so check that the window stays
up until provisioning finishes and that **Continue anyway** appears after a
failed required item.

During Setup Assistant:

| Keys | Action |
|---|---|
| ⌘L | Log panel. **Export…** writes all logs to `/Users/Shared/AppleBusinessOnboardLogs-<timestamp>` and shows the folder name; Finder does not open. |
| ⌃⌥⌘Q | Quit the window. Provisioning continues. |
| Space | Serial number barcode. With Keyboard navigation on, Space presses the focused button instead. |
| ⌃⌥⌘T | Root Terminal (macOS), if the window cannot be quit. |

If the window keeps showing "Waiting for the configuration profile…" for more
than a minute, check that the profile arrived:

```sh
ls -l "/Library/Managed Preferences/be.jordythery.applebusinessonboard.plist"
sudo profiles show -type configuration | grep -i applebusinessonboard
```

## Collecting diagnostics

```sh
ONBOARDD="/Applications/Utilities/Apple Business Onboard.app/Contents/MacOS/onboardd"
mkdir ~/Desktop/onboard
sudo cp /var/log/AppleBusinessOnboard/*.log ~/Desktop/onboard/
sudo "$ONBOARDD" status --json > ~/Desktop/onboard/status.json
log show --last boot --info \
    --predicate 'subsystem == "be.jordythery.applebusinessonboard"' \
    > ~/Desktop/onboard/unified.log
log show --last boot --style compact \
    --predicate 'process == "mdmclient" OR subsystem == "com.apple.ManagedClient"' \
    > ~/Desktop/onboard/mdm.log
```

Session and window events are only in the unified log, and so are the
guide's own lines: the `onboarding …` lines, "daemon not answering" and the
dry-run completion line. `onboard.log` is written by the background service
only. `mdm.log` shows when Apple Business delivered the profiles and the
package. To find the guide's lines (run this from an administrator account;
a standard user can't read these entries):

```sh
log show --last 1d --info \
    --predicate 'subsystem == "be.jordythery.applebusinessonboard" AND category == "app"' \
    | grep onboarding
```

## Re-running

```sh
sudo "$ONBOARDD" reset --device
sudo launchctl kickstart -k system/be.jordythery.applebusinessonboard.daemon
```

To test settings on a Mac that is not enrolled in device management, copy a bare
settings plist to `/Library/Managed Preferences/be.jordythery.applebusinessonboard.plist`
(owner root:wheel, mode 644).
