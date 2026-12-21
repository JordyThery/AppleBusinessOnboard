<p align="center">
  <img src="Docs/icon.png" width="128" alt="Apple Business Onboard app icon">
</p>

# Apple Business Onboard

*Profile-driven enrollment for Macs managed by the built-in device management
in Apple Business.*

[![Latest release](https://img.shields.io/github/v/release/JordyThery/AppleBusinessOnboard?label=release)](https://github.com/JordyThery/AppleBusinessOnboard/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/JordyThery/AppleBusinessOnboard/total)](https://github.com/JordyThery/AppleBusinessOnboard/releases)
![macOS 15+](https://img.shields.io/badge/macOS-15%2B-blue)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

A SwiftUI app and a root daemon, configured by a single settings profile.

| Stage | When | Runs as | Does |
|---|---|---|---|
| **Provisioning** | During Setup Assistant | root (`onboardd`) | Installomator labels, scripts, waits, device naming |
| **Onboarding** | At first login | the signed-in user | Wallpaper, Dock, default apps, open-and-sign-in steps |

The settings have a `provisioning` and an `onboarding` dictionary; either may
be omitted.

Apple Business installs the package during Setup Assistant, a few seconds
after enrollment. The provisioning window then covers Setup Assistant's
create-account pane while the apps install, and closes when provisioning is
done.

## Requirements

- macOS 15 or later, on Apple silicon or Intel.
- Apple Business with its built-in device management, and the Mac enrolled
  through Automated Device Enrollment.
- A **device Blueprint** with the Mac added to it by serial number.
- An https location for the package. A GitHub release asset works.

## Installation

In a device Blueprint, add:

1. A **custom configuration** with the settings profile
   (`Deploy/be.jordythery.applebusinessonboard.mobileconfig`, or your own).
2. The package under **macOS Packages**: the release's package link as the
   https URL, the SHA-256 hash from the release notes, and the bundle
   identifier `be.jordythery.applebusinessonboard`. On the package record,
   approve the login and background items with the service label prefix and
   the app bundle ID prefix `be.jordythery.applebusinessonboard`.

Then add the Mac to the Blueprint by serial number.
[`Docs/GettingStarted.md`](Docs/GettingStarted.md) walks through it;
[`Docs/Operations.md`](Docs/Operations.md) lists the installed files and where
state and logs are kept.

## Limits

- A device Blueprint is required. The settings are read only from a
  device-level profile.
- Apple Business does not host the package itself. It downloads it from the
  https URL on the package record.
- The user's own account, created in Setup Assistant, is the only admin
  account, and it stays an administrator.
- Status is only available on the Mac, with `onboardd status`. Apple Business
  has no custom attributes or scripts to report it.

## Documentation

| Document | Contents |
|---|---|
| [`Docs/GettingStarted.md`](Docs/GettingStarted.md) | First deployment, step by step |
| [`Docs/Configuration.md`](Docs/Configuration.md) | Every settings key |
| [`Docs/Operations.md`](Docs/Operations.md) | What to deploy, status, logs, troubleshooting |
| [`Docs/Onboarding-Behavior.md`](Docs/Onboarding-Behavior.md) | How each onboarding step is evaluated and applied |
| [`Docs/SetupAssistant-Findings.md`](Docs/SetupAssistant-Findings.md) | How Apple Business delivers the package and how the window behaves over Setup Assistant |
| [`Docs/TestRunbook.md`](Docs/TestRunbook.md) | Building, signing and testing a release on hardware |
| [`Deploy/`](Deploy/) | Settings profiles, ready to upload |
| [`ROADMAP.md`](ROADMAP.md) | What's planned next |

## Trying it

Both stages run without settings or a daemon, against an in-memory Mac:

```sh
open -a "Apple Business Onboard.app" --args --demo provisioning
open -a "Apple Business Onboard.app" --args --demo onboarding
```

## Network use

Apple Business Onboard contacts only:

- the download hosts of the apps your Installomator labels install (the
  example's `rosetta2` label uses Apple's software update service);
- the `logo`, icon and wallpaper URLs in your settings;
- the hosts in `network.requiredURLs` and `network.warnURLs`;
- whatever your own script items download.

The `help` URL is only shown as a QR code; the app doesn't open it. It sends
no analytics and has no server of its own.

## Building

Open `AppleBusinessOnboard.xcodeproj` and build the `AppleBusinessOnboard`
scheme, or run `Scripts/build-pkg.sh` for an installer package. Set
`TEAM_ID`, `DEVELOPER_ID_APP`, `DEVELOPER_ID_INSTALLER` and `NOTARY_PROFILE`
for a signed, notarized build. See [`Docs/TestRunbook.md`](Docs/TestRunbook.md).

| Path | Contents |
|---|---|
| `AppleBusinessOnboard/` | App target |
| `onboardd/` | Root daemon, embedded in the app bundle |
| `Packages/OnboardCore/` | `OnboardCore` (logic), `OnboardCLI` (`onboardd` subcommands), `OnboardUI` (views) |
| `LaunchServices/` | LaunchDaemon and LaunchAgent |
| `Scripts/` | Packaging, settings profile, uninstall and vendoring scripts |
| `Vendor/` | Bundled tools, pinned by checksum |

## Status

1.0.0 is in preparation. Changes are listed in [`CHANGELOG.md`](CHANGELOG.md).
Pilot it on a few Macs before deploying it to all of them.

Not yet verified on hardware: expiry of the ten-minute configuration wait,
fast user switching while the provisioning window is shown, and
onboarding-only settings.

Settings scripts run as root. The settings are read only from managed
preferences, and the app and daemon verify each other's code signature. The
code has had no external security review.

For enrollment problems, attach the export from the log panel (⌘L).

## Credits

Apple Business Onboard started as a fork of
[Intune Onboard](https://github.com/JordyThery/IntuneOnboard), the same app
for Macs managed by Microsoft Intune.

Inspired by **Jamf Setup Manager** and **Jamf Setup Checklist**. Apple
Business Onboard is an independent implementation and shares no code with
either.

Bundled, unmodified, under the Apache License 2.0:

| Tool | Upstream | Version | Used for |
|---|---|---|---|
| Installomator | [Installomator/Installomator](https://github.com/Installomator/Installomator) | `fb2b233` | App installation |
| dockutil | [kcrawford/dockutil](https://github.com/kcrawford/dockutil) | 3.1.3 | Dock |
| desktoppr | [scriptingosx/desktoppr](https://github.com/scriptingosx/desktoppr) | v0.5 | Wallpaper |
| utiluti | [scriptingosx/utiluti](https://github.com/scriptingosx/utiluti) | v1.5 | Default apps |

`onboardd` is built with
[swift-argument-parser](https://github.com/apple/swift-argument-parser)
(Apache License 2.0 with Runtime Library Exception).

Swedish and `existingMacs` were contributed by
[@peterwreiber](https://github.com/peterwreiber).

## Support

If Apple Business Onboard saves you time, you can [buy me a coffee](https://buymeacoffee.com/jordythery). ☕️

## Disclaimer

This tool is provided as-is, without warranty of any kind. Use it at your own risk. This is a personal project. It is not affiliated with or endorsed by my employer or Apple. Issues and pull requests are appreciated. Support is best-effort.

## License

[MIT](LICENSE). Bundled tools keep their own licenses.
