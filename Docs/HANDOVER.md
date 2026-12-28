# Handover: 28 December 2026

Written before moving to another Mac. It describes the state of Apple Business
Onboard on that date.

## To do well before 1 February 2027: publish the G2 package

The published `AppleBusinessOnboard-1.0.1.pkg` is signed with the old Installer
certificate. It stops installing on 1 February 2027. Publish the replacement
well before that date, so administrators have time to switch.

**Ready, not published** (28 December 2026):

- Package: `~/Developer/_releases/onboard-g2-resigned/AppleBusinessOnboard-1.0.1.pkg`
- SHA-256: `4aae72576b55b276bf0063812f6ad116b2735f052919d689ad950a1ecd78e389`
- Built from the tag `v1.0.1`, with the same version and build number. Signed
  with the new G2 Installer certificate (valid until 27 January 2028),
  notarized and stapled.
- It has 69 extra hidden `._` entries, which only hold macOS's
  `com.apple.provenance` marker. Jordy decided to keep the package like this.

**Still to do, in this order:**

1. Jordy test-installs the package on a separate Mac. Not done yet.
2. After that, and when Jordy says to publish: add a copy named
   `AppleBusinessOnboard-1.0.1-G2.pkg` to the existing GitHub release `v1.0.1`, next to
   the old file. Renaming doesn't change the checksum. Don't take the package
   from `dist/`: that one is the old package.
3. Update the release notes of `v1.0.1` with the new file name and checksum,
   and say that only the signature is new. The old checksum there is
   `9135fd2ae5fa7ab849c445244d8d43ab11d71e0540dafc4f6b2f867e5f732918`.
4. Download the published file and check that its SHA-256 matches.
5. Administrators update the package record in Apple Business with both the new
   URL (the file name is different) and the new SHA-256.

## What we were working on

The first public releases of Apple Business Onboard:

- 1.0.0 beta 1 and beta 2 (21 December), 1.0.0 (23 December) and 1.0.1
  (24 December), all on GitHub Releases. 1.0.1 is the latest.
- A documentation fix after 1.0.1: the Mac's enrollment must be approved in
  Apple Business, or it receives neither the package nor the settings.

No code work is in progress.

## What is done

- **1.0.1 is released and checked.** The project is at version 1.0.1, build 5.
  The package is notarized and on the release page. The SHA-256 and bundle
  identifier are in the release notes.
- **The website is up to date.** Every Apple Business Onboard pull request on
  jordythery.be is merged, including `apple-business-onboard-1.0.1` (#127) and
  `apple-business-onboard-enrollment-approval` (#130).
- **Intune Onboard is in step.** The 1.0.1 fixes are also in Intune Onboard
  1.4.1, where they were cherry-picked: script files that are missing or only
  readable by root, one log line per settings error, `reset --device`, and the
  Rosetta 2 example item.
- **main is clean and pushed** to GitHub (`origin/main` = local `main`).

## What is left

- **Unreleased:** the documentation entry about approving the enrollment is
  under "Unreleased" in `CHANGELOG.md`. It goes out with the next version. The
  website already has it.
- **Planned** (from `ROADMAP.md`):
  - Show the provisioning window in a signed-in user's session. This is a
    proposal only; the options are in
    `Design/provisioning-in-user-session.md`.
  - When the settings profile is there but invalid, say so in the window
    instead of "Waiting for the configuration profile…".
- **Not yet checked on a Mac:** a restart sent from Apple Business while the
  window covers Setup Assistant.
- **Later and maintenance:** see `ROADMAP.md`. It covers an Installomator
  release instead of a snapshot, no hot-linked logos, kiosk mode only for
  `_mbsetupuser`, clean log lines, a log file for the app, daemon unit tests,
  and signing as a separate step.

## Decisions Jordy made

- Apple Business Onboard is a fork of Intune Onboard and stays outside JTKit.
- Fixes move between the two apps only with `git cherry-pick`, naming the
  source commit. Nothing in `~/Developer/IntuneOnboard` is changed from here.
- Always "Apple Business". Intune and Microsoft are not named in the app or
  its docs, except the origin credit in the README.
- Release notes and the changelog are written for administrators: what
  changed for them, nothing about tests, reviews or tools (decided
  2026-11-01).
- Claude signs and notarizes the package only when Jordy asks for this app by
  name (decided 2026-12-28; before, Jordy did it himself in Terminal).
- Site changes go through a pull request. Jordy merges, which publishes the
  site.
- In the example profile, Rosetta 2 is installed with a script item, because
  Installomator has no label for it. The `mode` key is not set because it has
  no effect.
- `reset --device` removes only the provisioning state and keeps the
  downloaded wallpapers.

## Known problems

- The restart from Apple Business during enrollment (above) hasn't been
  tested.
- When the settings profile is invalid, the window still says it is waiting
  for the profile. The errors are in `onboard.log` and
  `onboardd validate-config`.
- A provisioning run after Setup Assistant (for example after
  `reset --device`) shows no window. Follow it with `onboardd status --json`
  and the logs.
- Xcode sometimes deletes
  `AppleBusinessOnboard.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`.
  Never commit that deletion.

## Not in Git: bring these across yourself

- **Signing, in the keychain:** the Developer ID Application and Developer ID
  Installer certificates with their private keys, and the notary profile
  `jordy-notary` (`intuneonboard-notary` on the old Mac). Without them, `Scripts/build-pkg.sh` can't sign or
  notarize. Create new certificates on the new Mac instead of copying the old ones, which
  expire on 1 February 2027. On the
  new Mac, either recreate the profile with
  `xcrun notarytool store-credentials jordy-notary`, or sign in with
  your Apple account in Xcode.
- **Ignored files:** `dist/AppleBusinessOnboard-1.0.1.pkg` (also on the 1.0.1
  release page) and `Design/app-icon-1024.png` (made from
  `Design/app-icon-source.png`). `build/` and `.build/` are rebuilt.
- **The `intune` remote** points to `~/Developer/IntuneOnboard`. Copy that
  folder too, or set the remote again with `git remote set-url intune <path>`.
- **The local branch `pr-1`** is the old pull request #1 (closed). Its fix is
  already on main as commit 005b1e8, so it can be deleted.

## Exact next step

On the new Mac (step 1 is done: on 28 December 2026 the 431 unit tests passed
and the app built):

1. Open `AppleBusinessOnboard.xcodeproj`, run `swift test` in
   `Packages/OnboardCore`, and build the `AppleBusinessOnboard` scheme. Both
   must pass.
2. Check signing:
   `security find-identity -v -p codesigning` lists the Developer ID
   Application certificate, and
   `xcrun notarytool history --keychain-profile jordy-notary` answers
   without an error.
3. Choose the next roadmap item. The smallest is "Invalid settings are shown
   as invalid". It is shared code, so it starts in Intune Onboard and comes
   here with `git cherry-pick`.
