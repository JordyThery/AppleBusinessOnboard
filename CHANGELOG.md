# Changelog

## Unreleased

- **Documentation:** approve the Mac’s enrollment in Apple Business; until
  then it receives neither the package nor the settings.

## 1.0.1 — 2026-12-24

- **Onboarding with path-based scripts.** Onboarding no longer stays away when
  a provisioning script given with `path` has been removed since, or is in a
  folder that only root can read. Contributed by
  [@MTL667](https://github.com/MTL667).
- **`reset --device` keeps the downloaded wallpapers.** It now removes only
  the provisioning state, so users keep their desktop picture.
- **MDM log tab shows read errors.** When the system log can’t be read or
  the read times out, the tab says so and shows the error, instead of
  reporting no activity. Entries that were read are still shown.
- **Invalid settings in `onboard.log`.** Every error in the settings profile is
  listed on its own line, instead of only the number of errors, and is logged
  once instead of every five seconds.
- **Example profile:** Rosetta 2 is installed with a script item, because
  Installomator has no label for it. The `mode` key, which has no effect, is
  no longer set.
- **Documentation:** validate a profile from root’s home folder instead of
  `/tmp`, and edit the starter profile before you upload it.

## 1.0.0 — 2026-12-23

First release of Apple Business Onboard, for Macs managed by the built-in
device management in Apple Business.

- **Provisioning during Setup Assistant.** Apple Business installs the
  package within seconds of enrollment. The provisioning window covers the
  create-account pane while Installomator labels, scripts and waits run, and
  closes when provisioning is done. If a required item fails, the user can
  retry it or continue setting up the Mac.
- **Onboarding at first login.** Wallpaper, Dock, default apps, and steps
  that open an app or a URL for the user to sign in.
- **Settings as a custom configuration.** The settings profile uses the
  managed-preferences format that Apple Business accepts. `Deploy/` has a
  starter profile to edit with your organization's details and apps, and an
  example with every key. `onboardd validate-config --path` checks a
  `.mobileconfig` directly.
- **No separate background-items profile.** The login and background items
  are approved on the package record, with the prefix
  `be.jordythery.applebusinessonboard`.
- **Waiting for the settings is expected.** The package and the settings
  profile arrive within seconds of each other, in either order, so the window
  may briefly show "Waiting for the configuration profile…". This is not an
  error.
- **MDM log tab.** The log panel (⌘L) shows the device-management entries
  from the system log alongside the app, Installomator and installer logs.
- **Status on the Mac.** `onboardd status` and `onboardd status --json`
  report both stages.
- **Built-in titles for untitled items.** Onboarding steps and provisioning
  items without a title in the settings show a built-in title, subtitle and
  icon in the user's language, such as Wallpaper, Dock, Default apps or Open
  1Password, instead of the item's id.
- **Log export folder name.** **Export…** in the log panel names the folder
  `AppleBusinessOnboardLogs-yyyyMMdd-HHmmss`, without a colon.
- **New app icon.**

Limits: a device Blueprint is required, the package must be hosted on an
https server (a GitHub release asset works), the user stays an administrator,
and status is only available on the Mac.

### Since 1.0.0-beta.2

These changes are ported from Intune Onboard 1.4.0.

- **Support address.** `organization.supportURL` is shown as plain text
  under the support text when a provisioning item fails.
- **Steps that are done count as done.** A `wallpaper` step, or an `open`
  step with `validatePath`, that failed but is done on the Mac is recorded
  as done, so the step, the "x of y done" count, `user.json` and the
  completion marker agree. When the background service doesn't answer, the
  step says so in the user's language.
- **Waiting for the Dock.** An unfinished step the user opens while the Dock
  waits for apps says which step it waits for and offers **Don't Wait**;
  finished steps don't. **Don't Wait**, or Continue, ends the wait and sets
  up the Dock with the apps that are installed.
- **Why setup can't start.** When a required address can't be reached, the
  window names it, over Setup Assistant and at login. A preflight check
  started by **Retry failed items** that fails ends the round at once. A
  damaged `device.json` no longer makes a finished Mac provision again: the
  window shows that setup can't start, and `onboard.log` says to restore the
  file or run `onboardd reset --device`.
- **`allowQuit: false` blocks only Quit.** Logging out, restarting and
  shutting down are no longer blocked. The guide opens again at the next
  login, and the window over Setup Assistant gives way to a restart or
  shutdown.
- **Nothing opens over Setup Assistant.** Exporting logs no longer opens
  Finder (the log panel shows the folder's name instead), and links in the
  help message are not opened. The app no longer starts inside Setup
  Assistant's own account.
- **Stricter settings checks.** A number outside its documented range is set
  to the nearest limit, with a warning in `onboard.log` and from
  `onboardd validate-config`. An Installomator `label` may only contain
  letters, digits, `_` and `-`. A `script` given by `path` runs only when
  every folder above it is owned by root and not writable by group or
  others. A downloaded wallpaper's file name keeps only letters, digits,
  `.`, `_` and `-`. `onboardd status` and `reset --user` no longer follow
  symbolic links inside the user's home folder.
- **`validate-config` explains more.** It warns when a file configures
  nothing, and refuses a single payload taken out of a profile, or a profile
  that isn't a complete configuration profile, with the reason and a link to
  the wrap instructions.
- **`reset --device`** prints the command that starts provisioning at once.
- **Icons retry.** An icon that couldn't be downloaded because the network
  was not up yet is tried again every 15 seconds, up to five times.
- **Keyboard and VoiceOver.** With Keyboard navigation on, Space presses the
  focused button. Onboarding steps can be opened from the keyboard and with
  VoiceOver, and the wallpaper thumbnails, the log export button and the
  help button have VoiceOver labels.
- **Better logs.** `onboard.log` records `reset --device` and
  `reset --user` with the time. The guide's lines, opening a step and
  **Export…** are in the unified log; the documentation gives the `log show`
  command that finds them.
- **Translation fixes** in German, Dutch, Swedish and Italian.

### Since 1.0.0-beta.1

- **Retry after preflight failures.** When preflight has failed three times,
  **Retry failed items** is offered too, over Setup Assistant next to
  **Continue anyway** and at login. A retry checks preflight and sets the
  device name again before running the items. Before, such a Mac was only
  provisioned again after `reset --device`. Failures less than 30 seconds
  apart count as one attempt, so a network that is still coming up after a
  restart no longer uses up all three attempts.
- **Setup that stops making progress.** If nothing changes over Setup
  Assistant for longer than the running item's `timeout` plus two minutes,
  the window says that setup is taking longer than expected and offers
  **Continue anyway**.
- **No more hangs.** Setup could stop indefinitely when a helper program
  finished very quickly; this affected provisioning items and onboarding
  steps. A wallpaper download is no longer cut off when the service stops
  shortly after starting, and has a time limit, so the step can no longer
  show its spinner forever.
- **Continue in the onboarding guide.** On an unfinished optional step,
  Continue skips it and moves on. On a required step that is not done, it
  stays and says that the step is required, instead of moving to a skipped
  step. Continue never starts a step. Reported by
  [@peterwreiber](https://github.com/peterwreiber).
- **The guide closes when it is complete.** Continue becomes **Done** as soon
  as the completion marker is written, also while skipped steps are still
  listed. Reported by [@peterwreiber](https://github.com/peterwreiber).
- **Interrupted steps.** A step that was running when the app quit is offered
  again at the next launch, and a skipped step that later runs is no longer
  listed as skipped. Reported by
  [@peterwreiber](https://github.com/peterwreiber).
- **Dock wait.** A Dock step that waits for apps (`waitForItemsTimeout`) shows
  which apps it waits for and the time left, for example "Waiting for Google
  Chrome… 4:30". Only the step that is running shows a spinner. Reported by
  [@peterwreiber](https://github.com/peterwreiber).
- **Clearer `onboard.log`.** It records when the window over Setup Assistant
  actually closes, logs "daemon not answering" once per launch, and marks the
  completion line of a dry run "(dry run, not saved)". An `open` step that
  has opened its app is logged as waiting for the user, and is stored as done
  once its `validatePath` exists. Reported by
  [@peterwreiber](https://github.com/peterwreiber).
