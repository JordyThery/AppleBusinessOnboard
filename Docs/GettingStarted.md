# Getting started

Three steps: see it run, validate your settings in dry run, then enroll a
Mac. Only the last step changes anything.

Everything you deploy goes into one **device Blueprint** in Apple Business: a
custom configuration with the settings and the package under macOS Packages.
Apple Business does not host the package; it downloads it from the https URL
you give it, such as the package link of a GitHub release.

## 1. Run the demo

Download `AppleBusinessOnboard-<version>.pkg` (for 1.0.1:
`AppleBusinessOnboard-1.0.1-G2.pkg`) from the
[latest release](https://github.com/JordyThery/AppleBusinessOnboard/releases/latest)
and install it. Without a settings profile, the app then opens a window that
waits ten minutes for one. Quit it with **⌘Q**; the demo doesn't need it.
Then run:

```sh
open -a "Apple Business Onboard.app" --args --demo provisioning
open -a "Apple Business Onboard.app" --args --demo onboarding
```

The provisioning demo includes a failing item. Press **⌘L** for the log
panel, which is the only log view available during Setup Assistant. The
onboarding demo is interactive and applies nothing.

## 2. Configure in dry run

This needs one Mac that is already enrolled in Apple Business and added to a
device Blueprint by serial number. With `dryRun` set, the app renders every
step and changes nothing.

### Create the settings

Save as `my-settings.plist`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>dryRun</key>
	<true/>
	<key>organization</key>
	<dict>
		<key>name</key>
		<string>Contoso</string>
		<key>accentColor</key>
		<string>#0F6CBD</string>
		<key>supportText</key>
		<string>IT service desk · +32 (0)3 123 45 67</string>
	</dict>
	<key>provisioning</key>
	<dict>
		<key>items</key>
		<array>
			<dict>
				<key>id</key>
				<string>chrome</string>
				<key>kind</key>
				<string>installomator</string>
				<key>label</key>
				<string>googlechromepkg</string>
				<key>title</key>
				<string>Google Chrome</string>
			</dict>
		</array>
	</dict>
	<key>onboarding</key>
	<dict>
		<key>items</key>
		<array>
			<dict>
				<key>id</key>
				<string>welcome</string>
				<key>kind</key>
				<string>message</string>
				<key>title</key>
				<string>Welcome to your new Mac</string>
				<key>subtitle</key>
				<string>A few quick steps and your Mac is ready.</string>
				<key>icon</key>
				<string>symbol:hand.wave</string>
			</dict>
			<dict>
				<key>id</key>
				<string>dock</string>
				<key>kind</key>
				<string>dock</string>
				<key>title</key>
				<string>Dock</string>
				<key>subtitle</key>
				<string>We recommend adding these apps.</string>
				<key>dockStrategy</key>
				<string>add</string>
				<key>items</key>
				<array>
					<string>/Applications/Google Chrome.app</string>
				</array>
			</dict>
		</array>
	</dict>
</dict>
</plist>
```

Replace the organization values. Inside `organization`, `name` is required;
each item needs an `id` and a `kind`. Unknown keys cause the whole profile to
be rejected, so misspellings are reported rather than ignored.

### Wrap as a profile

Apple Business accepts the settings only as a managed-preferences payload
(`com.apple.ManagedClient.preferences`). macOS writes the settings inside it to
`/Library/Managed Preferences/be.jordythery.applebusinessonboard.plist`, where
the app reads them.

Save as `wrap.py` and run
`python3 wrap.py my-settings.plist my-profile.mobileconfig`:

```python
import os, plistlib, sys, uuid
settings = plistlib.load(open(sys.argv[1], "rb"))
domain = "be.jordythery.applebusinessonboard"
# Fixed UUIDs, made once from the settings file's name: re-wrapping after an
# edit gives the same identifiers, so the new version replaces the old one on
# the Mac. Rename the settings file to get a new profile.
name = os.path.basename(sys.argv[1])
seed = uuid.uuid5(uuid.NAMESPACE_URL, f"{domain}/{name}")
payload = {"PayloadType": "com.apple.ManagedClient.preferences",
           "PayloadIdentifier": f"{domain}.settings",
           "PayloadUUID": str(uuid.uuid5(seed, "payload")).upper(),
           "PayloadVersion": 1,
           "PayloadDisplayName": "Apple Business Onboard settings",
           "PayloadContent": {domain: {"Forced": [
               {"mcx_preference_settings": settings}]}}}
plistlib.dump({"PayloadContent": [payload], "PayloadType": "Configuration",
               "PayloadIdentifier": f"{domain}.profile",
               "PayloadUUID": str(uuid.uuid5(seed, "profile")).upper(),
               "PayloadScope": "System", "PayloadVersion": 1,
               "PayloadDisplayName": "Apple Business Onboard"},
              open(sys.argv[2], "wb"))
```

Edit the `.plist` and re-wrap; do not edit the `.mobileconfig` directly. The
files in `Deploy/` are made the same way by `Scripts/make-example-profile.sh`.

### Validate

On a Mac with the package installed, validate the profile you are about to
upload. `validate-config` unwraps it, and only reads root-owned files. Copy it
into root's home folder, which other accounts can't write to:

```sh
sudo install -o root -g wheel -m 644 my-profile.mobileconfig /var/root/check.mobileconfig
sudo "/Applications/Utilities/Apple Business Onboard.app/Contents/MacOS/onboardd" \
    validate-config --path /var/root/check.mobileconfig
```

Expected output:

```
OK — schemaVersion 1, 1 provisioning item(s), 2 onboarding item(s)
```

Errors name the exact key:

```
configuration invalid:
  - config.onboarding.items[1].dockStrategie: unknown key — nothing in this build reads it here (misspelled, or from an older schema?)
```

The bare `my-settings.plist` can be validated the same way. A file without
items prints `warning: nothing is configured`.

### Upload

In Apple Business, add a **custom configuration** to a **device Blueprint**
and upload `my-profile.mobileconfig`. Add the test Mac to the Blueprint by
serial number.

The settings are read only from a device-level profile:
`/Library/Managed Preferences/be.jordythery.applebusinessonboard.plist`.

### Check

Once the profile appears in System Settings → General → Device Management,
install the package on the test Mac and log out and back in. The onboarding
window shows your branding and a **DRY RUN** badge. It reappears at every
login until `dryRun` is removed.

## 3. Enroll a Mac

Provisioning runs during Setup Assistant, so this step needs a Mac you can
erase, assigned to Apple Business.

1. Remove `dryRun`, re-wrap the settings and replace the profile in the
   custom configuration.
2. In the same device Blueprint, add the package under **macOS Packages**.
   From the [latest release](https://github.com/JordyThery/AppleBusinessOnboard/releases/latest),
   copy the link of `AppleBusinessOnboard-<version>.pkg` (for 1.0.1:
   `AppleBusinessOnboard-1.0.1-G2.pkg`) as the https URL, and the SHA-256 hash
   of that same file from the release notes. The bundle identifier is
   `be.jordythery.applebusinessonboard`.
3. On the package record, approve the login and background items:
   - service label prefix `be.jordythery.applebusinessonboard`
   - app bundle ID prefix `be.jordythery.applebusinessonboard`

   Without this, macOS shows "Background Items Added" and the user can switch
   the agent off.
4. Make sure the Mac is in the Blueprint, added by serial number.
5. Approve the Mac for management: when you add it to the Blueprint, or on
   its page in Apple Business once it enrolls. See
   [Approve the enrollment](#approve-the-enrollment).

Erase the Mac and enroll it. Apple Business installs the package during Setup
Assistant, within seconds of enrollment (7 to 17 seconds in two test
enrollments), and the provisioning window covers the create-account pane while
the apps install. The package and the settings profile arrive within seconds
of each other, in either order, so the window may briefly show "Waiting for
the configuration profile…", which is normal. Press **⌘L** during Setup
Assistant to follow the log.

Apple Business does not hold Setup Assistant until provisioning is done. The
window is what keeps the user on the create-account pane, and **Continue
anyway** (see [Failures](Configuration.md#failures)) lets them move on if a
required item fails.

### Approve the enrollment

Apple Business doesn't manage a Mac in a device Blueprint until its
enrollment is approved. Until then it sends neither the package nor the
settings: Setup Assistant shows no Apple Business Onboard window, and there is
nothing in the app's logs because the app isn't installed.

To approve, go to **Devices** → **Inventory** in Apple Business and select the
Mac. Its page shows a "Pending Approval" notice with the serial number, the
certificate fingerprint, the operating system and the date enrolled. Click
**Approve**. Apple Business confirms "Device Approved", and the package
installs within seconds, while the Mac is still in Setup Assistant.

If the Mac was enrolled twice in a short time, the notice reads "2 devices
with the same serial number are pending approval" and lists both. Approve only
the newest.

For new Macs you can skip this: when you add them to the device Blueprint,
select **Approve recently added devices for management without manual
review** in the confirmation step. According to Apple, this only applies to
devices that Apple Business has never approved and managed before. A Mac that
is erased and enrolled again can need approval again. See
[Apple's guide to enrollment methods](https://support.apple.com/guide/business/enrollment-methods-axma9a72e8a5/web).

See [`Operations.md`](Operations.md) for the full deployment reference.

## Troubleshooting

`onboardd` isn't on the `PATH`; set it once:

```sh
ONBOARDD="/Applications/Utilities/Apple Business Onboard.app/Contents/MacOS/onboardd"
sudo "$ONBOARDD" status
sudo cat /var/log/AppleBusinessOnboard/onboard.log
```

| Symptom | Cause |
|---|---|
| No window appears during Setup Assistant, and there is nothing in the app's logs | The Mac's enrollment is not approved yet, so Apple Business has sent neither the package nor the settings. In Apple Business, the package's Install Status shows no installation or stays at Install Pending, and the Mac's page has no Lock Device and no Apps and Configurations tabs. Approve the Mac on its page: see [Approve the enrollment](#approve-the-enrollment). |
| No window at all | `requireADE` is on and the Mac was not enrolled through ADE. `onboardd status` reports `not applicable (requireADE)`. |
| "Waiting for the configuration profile…" for more than a minute | The profile is not in the Mac's device Blueprint, the Mac is not in the Blueprint, or the settings are invalid (for example a misspelled key). For invalid settings, `onboard.log` lists each error once, on its own line, and `validate-config` prints the same list. A missing or insecure `path` script file also makes the settings invalid here. A few seconds of waiting is normal: the package and the profile arrive within seconds of each other, in either order. |
| `validate-config` names a payload type and refuses the profile | The `.mobileconfig` is not in the managed-preferences format; re-wrap it with `wrap.py`. |
| Provisioning does not run again | It already completed. Run `sudo "$ONBOARDD" reset --device` to repeat it. |
| Steps succeed but nothing changes | `dryRun` is still set. |
| `validate-config` warns that nothing is configured | The file has no provisioning and no onboarding items. |
| A Dock app was not added | It is not installed; missing apps are skipped. |
| A failed item did not stop provisioning | A failure never stops the other items; a failed `required` item only withholds the completion marker. An item is tried up to three times in total, then offered with **Retry failed items** (over Setup Assistant next to **Continue anyway**, or at the next login). |

## Starting over

```sh
sudo "$ONBOARDD" reset --device          # provisioning
sudo "$ONBOARDD" reset --user <name>     # onboarding, that user
sudo sh Scripts/uninstall.sh             # everything
```

After `reset --device`, provisioning runs at the next start of the
background service: the next restart, or when the app asks it for
something. To start it at once:

```sh
sudo launchctl kickstart -k system/be.jordythery.applebusinessonboard.daemon
```

`uninstall.sh` isn't installed on the Mac: run it from a copy of the
repository, or of the release's source.

Steps already in their desired state complete without being repeated.
