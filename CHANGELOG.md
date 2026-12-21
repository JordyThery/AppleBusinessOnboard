# Changelog

## Unreleased

### 1.0.0

First release of Apple Business Onboard, for Macs managed by the built-in
device management in Apple Business.

- **Provisioning during Setup Assistant.** Apple Business installs the
  package a few seconds after enrollment. The provisioning window covers the
  create-account pane while Installomator labels, scripts and waits run, and
  closes when provisioning is done. If a required item fails, the user can
  retry it or continue setting up the Mac.
- **Onboarding at first login.** Wallpaper, Dock, default apps, and steps
  that open an app or a URL for the user to sign in.
- **Settings as a custom configuration.** The settings profile uses the
  managed-preferences format that Apple Business accepts. Both profiles in
  `Deploy/` are ready to upload, and `onboardd validate-config --path` checks
  a `.mobileconfig` directly.
- **No separate background-items profile.** The login and background items
  are approved on the package record, with the prefix
  `be.jordythery.applebusinessonboard`.
- **Waiting for the settings is expected.** The package arrives a few seconds
  before the settings profile; the window shows that it is waiting until the
  profile is there.
- **MDM log tab.** The log panel (⌘L) shows the device-management entries
  from the system log alongside the app, Installomator and installer logs.
- **Status on the Mac.** `onboardd status` and `onboardd status --json`
  report both stages.
- **Built-in titles for untitled items.** Onboarding steps and provisioning
  items without a title in the settings show a built-in title, subtitle and
  icon in the user's language, such as Wallpaper, Dock, Default apps or Open
  Company Portal, instead of the item's id.
- **Log export folder name.** **Export…** in the log panel names the folder
  `AppleBusinessOnboardLogs-yyyyMMdd-HHmmss`, without a colon.
- **New app icon.**

Limits: a device Blueprint is required, the package must be hosted on an
https server (a GitHub release asset works), the user stays an administrator,
and status is only available on the Mac.
