# Apple Business Onboard: instructions for Claude

My working rules are in `~/Developer/CLAUDE.md`; read it if it isn't loaded, for example in a worktree somewhere else.

## What it is

A fork of Intune Onboard for Macs managed by the built-in device management in Apple Business. A root daemon (`onboardd`) runs provisioning during Setup Assistant, and a SwiftUI app shows it and runs onboarding at first login. Both are configured by one settings profile in the managed-preferences format. It is not part of JTKit: don't add JTKit to it or move its code there.

## How to work on it

- Open `AppleBusinessOnboard.xcodeproj`. The logic, the `onboardd` subcommands and the views live in the local package `Packages/OnboardCore`.

## Intune Onboard

- `~/Developer/IntuneOnboard` is a git remote here named `intune`, fetch only (push is disabled). Intune Onboard has this repository as its remote `applebusiness`, also fetch only.
- Fixes move between the two with `git cherry-pick`, never by rewriting them by hand. Name the source commit in the commit message.
- The shared code stays identical, apart from these differences:
  - the app name and the identifier `be.jordythery.applebusinessonboard`;
  - paths;
  - the version;
  - the **MDM** log tab instead of the Intune log tab;
  - the managed-preferences profile format;
  - no `demoteUser` step;
  - the example apps: Google Chrome, Slack, Zoom, 1Password.
- Never change anything in `~/Developer/IntuneOnboard` from here.

## Writing rules

- App text: American English, curly apostrophes (’).
- Always "Apple Business", never "Apple Business Manager" or "ABM".
- No mention of Intune or Microsoft in the app, its examples or its documentation, except the origin credit in the README. The changelog and release notes may name Intune Onboard where a change was ported from it.
- CHANGELOG entries and GitHub release notes are written for administrators.

## Testing

- Run the OnboardCore unit tests (`swift test` in `Packages/OnboardCore`) and build the `AppleBusinessOnboard` scheme. `DeployExampleTests` fails when a `.mobileconfig` in `Deploy/` differs from its `.plist`: regenerate them with `Scripts/make-example-profile.sh`.
- A UI test runs behind the shared lock, one at a time across all apps: `../JTKit/Scripts/test-lock.sh "Apple Business Onboard UI test" xcodebuild test …`.
- Xcode sometimes deletes `AppleBusinessOnboard.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` from disk. Never commit that deletion.

## Releasing

The steps, the signing command and what is still to do are in `~/Developer/_rules/apps/AppleBusinessOnboard.md`.
