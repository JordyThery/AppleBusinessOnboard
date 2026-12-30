# Operations

## Installed files

| Path | Contents |
|---|---|
| `/Applications/Utilities/Apple Business Onboard.app` | App, daemon (`Contents/MacOS/onboardd`) and bundled tools |
| `/Library/LaunchDaemons/be.jordythery.applebusinessonboard.daemon.plist` | Daemon; runs provisioning |
| `/Library/LaunchAgents/be.jordythery.applebusinessonboard.agent.plist` | Agent; runs onboarding at login |
| `/Library/Application Support/AppleBusinessOnboard/` | Device state and downloaded wallpapers |
| `~/Library/Application Support/AppleBusinessOnboard/state/user.json` | Onboarding state per user |
| `/var/log/AppleBusinessOnboard/` | `onboard.log`, `onboard-installomator.log` and their rotated archives (`.1`, `.2`, …); `onboardd.stdout.log`, `onboardd.stderr.log` |

## Deploying in Apple Business

Everything goes into one **device Blueprint**. Add the Mac to the Blueprint by
serial number.

1. **Settings profile** (required). A **custom configuration** with your own
   profile, made from the starter in `Deploy/` after you edit it: as shipped,
   the starter installs four example apps, replaces the Dock and has
   placeholder organization values. It must use the managed-preferences format (`com.apple.ManagedClient.preferences`);
   Apple Business accepts no other. See
   [Wrap as a profile](GettingStarted.md#wrap-as-a-profile).
2. **Package** (required). `AppleBusinessOnboard-<version>.pkg` (for 1.0.1:
   `AppleBusinessOnboard-1.0.1-G2.pkg`) under **macOS Packages**:
   - **URL**: the https link of the package on the
     [latest release](https://github.com/JordyThery/AppleBusinessOnboard/releases/latest).
     Apple Business does not host the package; it downloads it from this URL.
     A GitHub release asset works.
   - **SHA-256 hash**: of that same file, from the release notes.
   - **Bundle identifier**: `be.jordythery.applebusinessonboard`.
3. **Login and background items** (required). On the package record, approve
   them with:
   - service label prefix `be.jordythery.applebusinessonboard`
   - app bundle ID prefix `be.jordythery.applebusinessonboard`

   This covers the daemon and the agent. Without it, macOS shows "Background
   Items Added" and lets the user switch the agent off.
4. **Enrollment approval** (required). Apple Business sends nothing to the
   Mac until its enrollment is approved, on the Mac's page or when you add it
   to the Blueprint: see [Approve the enrollment](GettingStarted.md#approve-the-enrollment).

Apple Business installs the package during Setup Assistant, within seconds
of enrollment (7 to 17 seconds in two test enrollments). The package and the
settings profile arrive within seconds of each other, in either order, so the
window may briefly show "Waiting for the configuration profile…". This is
normal, not an error. If no profile arrives within ten minutes, the
app tries again at the next login.

Apple Business does not hold Setup Assistant while the package runs. The
provisioning window covers the create-account pane and is the only thing that
keeps the user there.

### Limits

- A device Blueprint is required: the settings are read only from a
  device-level profile, and the package is installed for the device.
- Apple Business does not host the package. Keep the release asset, or your
  own copy on an https server, available for as long as Macs enroll.
- The user's own account, created in Setup Assistant, is the only admin
  account. It stays an administrator.
- Apple Business has no scripts or custom attributes, so status is only
  available on the Mac.
- Not yet tested on hardware: the end of the ten-minute wait for the
  settings profile, fast user switching while the provisioning window is
  shown, a restart sent from Apple Business while the window is over Setup
  Assistant, and settings with only an `onboarding` dictionary. Pilot on a few
  Macs before deploying to all of them.
- Script items in the settings run as root. The settings are read only from
  managed preferences, and the app and the daemon verify each other's code
  signature. The code has had no external security review.

## Status

Status is read on the Mac itself:

```sh
ONBOARDD="/Applications/Utilities/Apple Business Onboard.app/Contents/MacOS/onboardd"
sudo "$ONBOARDD" status          # one line for both stages
sudo "$ONBOARDD" status --json   # per-item detail
```

Example lines:

```
provisioning: complete (4/4) · onboarding: in progress (jordy, 3/8)
provisioning: failed (1 failed, 4/4 finished) · onboarding: no console user
provisioning: not applicable (requireADE)
provisioning: skipped (existing Mac) · onboarding: complete (jordy)
```

| Value | Meaning |
|---|---|
| `not applicable (requireADE)` | `requireADE` is set and the Mac was not enrolled through ADE; nothing runs. |
| `skipped (existing Mac)` | `existingMacs` marked the Mac complete without running either stage. |
| `onboarding: no console user` | Nobody is signed in, for example during Setup Assistant. |

## Logs

Press **⌘L** in the app for the log panel. It has tabs for Apple Business
Onboard, Installomator, the macOS installer and **MDM**, and **Export…** copies
them to `/Users/Shared`. During Setup Assistant it is the only way to view
logs. There the export does not open Finder; the panel shows the folder's
name instead, and links in the help message are not opened.

The MDM tab shows the last hour of device-management entries from the
unified log (the `mdmclient` process and the `com.apple.ManagedClient`
subsystem): enrollment, the profiles and the package arriving. It refreshes
every ten seconds. When the unified log can't be read, or `log show` takes
longer than 20 seconds, the tab says so and shows the first line of the error, above any entries it
did read.
The export saves the same entries, plus those of the
`profiles` command, as `mdm-unified-log.txt`.

Script output is logged line by line in `onboard.log`, prefixed with the
item id. Every user on the Mac can read it, so scripts must not print
secrets:

```
item rosetta: starting (attempt 1)
[rosetta] status: Rosetta 2 already installed
item rosetta: success
```

`onboard.log` is written by the background service only. The app's own lines,
such as the guide's `onboarding …` lines, "daemon not answering" and window
events, are in the unified log. From an administrator account (a standard
user can't read these entries):

```sh
log show --last 1d --info \
    --predicate 'subsystem == "be.jordythery.applebusinessonboard" AND category == "app"' \
    | grep onboarding
```

## Running again

```sh
sudo "$ONBOARDD" reset --device          # provisioning
sudo "$ONBOARDD" reset --user <name>     # onboarding, that user
```

Steps already in their desired state complete without being repeated.

`reset --device` always makes provisioning run again, also on a Mac that
`existingMacs` skipped or would skip. It removes the device state and
`progress.json`, and keeps the downloaded wallpapers. It leaves a `device.json`
that records the reset (`resetAt`) and has no completion marker. Until the next run starts,
`status` reports `provisioning: not started`, and `status --json` shows
`deviceResetAt`.

On a Mac that is already set up, a provisioning re-run (`reset --device`, then
`sudo launchctl kickstart -k system/be.jordythery.applebusinessonboard.daemon`) runs
in the background without a window. The provisioning window opens by itself
only during Setup Assistant, and the agent decides whether to show anything
only at login.

To follow the run:

- Open Apple Business Onboard from `/Applications/Utilities` while it runs. It shows
  the provisioning progress if the signed-in user has no onboarding steps
  left. If onboarding steps remain, it shows onboarding instead.
- `sudo "$ONBOARDD" status --json`
- The log panel (**⌘L**) in the app.
- `/var/log/AppleBusinessOnboard/onboard-installomator.log`

After the run, a failure is shown at the next login, with **Retry failed
items**. A successful run shows nothing.

## Upgrading

On the package record, replace the URL and the SHA-256 hash with those of the
new release. The installer restarts the daemon and agent without a reboot.
State is kept: completed provisioning and onboarding do not run again.
How quickly Apple Business installs an updated package record on Macs that
are already enrolled has not been tested yet.

## Uninstalling

```sh
sudo sh Scripts/uninstall.sh
```

Run it from a copy of the repository (or the release's source): the package
doesn't install it. It removes the app, the launchd jobs, all state and logs.
