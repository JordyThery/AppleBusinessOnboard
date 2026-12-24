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
4. Erase the Mac and enroll it. Keep the Mac's page in Apple Business
   (**Devices** → **Inventory**) open, and click **Approve** as soon as the
   "Pending Approval" notice appears. See
   [Approve the enrollment](GettingStarted.md#approve-the-enrollment).
   Apple Business installs the package during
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

### Script files given by path

This checks that a provisioning script given with `path` runs when it is in a
folder only root can read, and that onboarding still opens when a script has
removed itself. The files must exist before the daemon reads the settings, so
run it on a Mac that is already enrolled.

1. Create the two scripts in a folder only root can read:

   ```sh
   sudo mkdir -p -m 700 /Library/OnboardTest/Scripts
   printf '#!/bin/zsh\necho "status: root-only script ran"\n' \
     | sudo tee /Library/OnboardTest/Scripts/root-only.sh >/dev/null
   printf '#!/bin/zsh\nrm -f /Library/OnboardTest/Scripts/remove-me.sh\necho "status: removed itself"\n' \
     | sudo tee /Library/OnboardTest/Scripts/remove-me.sh >/dev/null
   sudo chmod 700 /Library/OnboardTest
   sudo chmod 755 /Library/OnboardTest/Scripts/*.sh
   ```

   The script runs from a copy, so `remove-me.sh` names its own path instead
   of using `$0`.
2. Add two `script` items to the provisioning items in the settings profile,
   with `path` set to `/Library/OnboardTest/Scripts/root-only.sh` and
   `/Library/OnboardTest/Scripts/remove-me.sh`, and keep the onboarding items.
   Check the profile on the Mac with `validate-config` (see
   [Configuration](Configuration.md)).
3. Run provisioning again (see [Re-running](#re-running)). Both items must
   end as done in `onboard.log`, and `remove-me.sh` must be gone.
4. Create a new local user and log in as that user. The onboarding guide must
   open, with every onboarding step.

`validate-config` now reports the settings as invalid, because `remove-me.sh`
no longer exists. That is expected: the daemon and `validate-config` check the
files, and the app at login does not. Afterwards, remove the test folder with
`sudo rm -rf /Library/OnboardTest` and the two items from the profile.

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
