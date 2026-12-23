# Changelog

## Unreleased

### 1.0.0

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
  managed-preferences format that Apple Business accepts. Both profiles in
  `Deploy/` are ready to upload, and `onboardd validate-config --path` checks
  a `.mobileconfig` directly.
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
- **Onboarding with path-based scripts.** Onboarding no longer stays away when
  a provisioning script given with `path` has been removed since, or is in a
  folder that only root can read.
- **Invalid settings in `onboard.log`.** Every error in the settings profile is
  listed, instead of only the number of errors, and is logged once instead of
  every five seconds.
