# Apple Business Onboard: instructions for Claude

## What it is

A fork of Intune Onboard for Macs managed by the built-in device management in Apple Business. A root daemon (`onboardd`) runs provisioning during Setup Assistant, and a SwiftUI app shows it and runs onboarding at first login. Both are configured by one settings profile in the managed-preferences format. It is not part of JTKit: don't add JTKit to it or move its code there.

## How to work on it

- Open `AppleBusinessOnboard.xcodeproj`. The logic, the `onboardd` subcommands and the views live in the local package `Packages/OnboardCore`.
- Jordy is not a programmer: explain changes in plain language and work in small steps.
- After committing on main, push main to origin straight away.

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
- CHANGELOG entries and GitHub release notes are written for administrators: concise, saying what changed for them. Never mention tests, reviews, AI tools or how a problem was found.

## Testing

- Run the OnboardCore unit tests (`swift test` in `Packages/OnboardCore`) and build the `AppleBusinessOnboard` scheme. `DeployExampleTests` fails when a `.mobileconfig` in `Deploy/` differs from its `.plist`: regenerate them with `Scripts/make-example-profile.sh`.
- Run a UI test when it's needed, without asking (decided by Jordy on 2026-12-28). One at a time on this Mac, across all apps: `../JTKit/Scripts/test-lock.sh "Apple Business Onboard UI test" xcodebuild test …`.
- Xcode sometimes deletes `AppleBusinessOnboard.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved` from disk. Never commit that deletion.

## Releasing

In this order:

1. Set the version (`MARKETING_VERSION`) and the build number (`CURRENT_PROJECT_VERSION`) in the project, and update `CHANGELOG.md`.
2. Commit and push main.
3. Build the signed package only when Jordy asks to sign and notarize Apple Business Onboard by name in that conversation, after his check by hand (decided by Jordy on 2026-12-28). A go for one release never counts for another.

   ```sh
   TEAM_ID="K3LQ9NPBMG" NOTARY_PROFILE="jordy-notary" VERSION="<version>" \
   DEVELOPER_ID_APP="<Developer ID Application identity>" \
   DEVELOPER_ID_INSTALLER="<Developer ID Installer identity>" \
   Scripts/build-pkg.sh
   ```

   `security find-identity -v` lists the two identities. Never print or ask for a password: when a certificate or the notary profile is missing, stop and tell Jordy.
4. Check the package in `dist/`: `xcrun stapler validate` and `spctl -a -vvv -t install` (it must be accepted, "Notarized Developer ID"). Compute its hash with `shasum -a 256`.
5. Write the release notes: what changed, and for the package record in Apple Business the package URL (`https://github.com/JordyThery/AppleBusinessOnboard/releases/download/v<version>/AppleBusinessOnboard-<version>.pkg`), the SHA-256 hash and the bundle identifier `be.jordythery.applebusinessonboard`.
6. Publish with `gh release create v<version>` and the package. Add `--prerelease` for beta versions.
7. Download the published asset without signing in (`curl -L` on the public URL, into an empty folder) and check that its SHA-256 matches the release notes.
8. Website: follow `../jordythery.be/CLAUDE.md` on main, section "When an app is released". Check `src/content/apps/apple-business-onboard.md` against the released README and CHANGELOG, run `npm run build` (it must pass), and open a pull request on branch `apple-business-onboard-<version>`. Never push site changes to main. Jordy merges, which publishes the site.
