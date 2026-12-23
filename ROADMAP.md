# Roadmap

At the next release:

- **Operations.md, Running again:** say that `reset --device` removes only
  the device state and `progress.json`, and keeps the downloaded wallpapers.
  Add it when the version that does this is released.
- **Operations.md, MDM tab:** say that when the unified log can't be read,
  or `log show` takes longer than 20 seconds, the tab says so and shows the
  first line of the error, above any entries it did read. Add it when the
  version that does this is released.

Planned:

- **Provisioning in a signed-in user's session.** When a slow download lets
  the user finish Setup Assistant and reach the desktop before provisioning
  is done, show the provisioning window in their session instead of leaving
  the run without a window. Provisioning must then show before onboarding, so
  the user sees the apps arrive before the guide starts.
  [`Design/provisioning-in-user-session.md`](Design/provisioning-in-user-session.md)
  describes the options.
- **Invalid settings are shown as invalid:** when the settings profile is
  there but invalid, the window says so and points to `onboard.log` and
  `onboardd validate-config`, instead of "Waiting for the configuration
  profile…". A corrected profile is still picked up by itself.

Not yet checked on a Mac:

- **A restart sent from Apple Business while the window is over Setup
  Assistant.** The window gives way to a restart or shutdown; a restart sent
  from Apple Business during enrollment has not been checked yet.

Later:

- **Installomator from a release:** vendor a tagged Installomator release
  instead of a snapshot of `main`, and check the helper packages' signatures
  (dockutil, desktoppr, utiluti) before extracting them.
- **No hot-linked logos:** the starter profile loads its app icons from
  Jamf's app catalog and `--demo` loads one from Wikimedia; use icons that
  come with the app, or SF Symbols, instead.
- **Kiosk mode only for Setup Assistant:** `--mode setup-assistant` can be
  started by any user and shows a window that cannot be quit (⌃⌥⌘Q still
  works); start it only for `_mbsetupuser`.
- **Clean log lines from the app:** item ids that the app reports with
  Continue anyway are written to `onboard.log` as received; strip line
  breaks.
- **A log file for the app:** the guide's lines (`onboarding …`, "daemon not
  answering", the dry-run completion line) are only in the unified log,
  which a standard user can't read with `log show`. Let the app write its own
  log file and include it in Export.

Maybe later:

- Other onboarding steps while an optional step waits (an idea, not planned):
  the waiting step keeps its countdown and an "Add now" button that goes
  ahead with the apps already installed, the rest of the guide stays usable,
  and the completion marker waits until that step ends. Required steps would
  still hold the guide.

Maintenance:

- **Unit tests for the daemon's own code:** `DaemonCoordinator` has none
  today. Start with the Retry run claim (two Retry requests at the same
  moment start one run), then the stop on an unreadable `device.json` and
  the expired configuration wait over Setup Assistant.
- **Signing as a separate step:** `build-pkg.sh` signs and notarizes when the
  variables are set; make that an explicit, separate step.
