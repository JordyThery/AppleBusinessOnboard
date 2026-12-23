# Setup Assistant integration

Technical notes on how Apple Business delivers the app and how the
provisioning window is shown during Setup Assistant.

## Apple Business

Observed in two test enrollments in December 2026:

- Apple Business installs the package during Setup Assistant, within
  seconds of enrollment: after 17 seconds in one test enrollment and 7 seconds
  in the other.
- The provisioning window covers the create-account pane, as it does with
  other MDM solutions.
- There is no Setup Assistant hold (`AwaitDeviceConfigured` is off). Setup
  Assistant does not wait for provisioning; the window is the only thing that
  keeps the user on the create-account pane.
- The package and the settings profile arrive within seconds of each other,
  in either order: the profile arrived after the package in one test
  enrollment and just before it in the other. When the package is first, the
  daemon waits for `/Library/Managed Preferences/be.jordythery.applebusinessonboard.plist`,
  and the window briefly shows "Waiting for the configuration profile…". This wait is
  the normal path, not an error: it is not logged as one and does not count as
  a failed attempt.
- Apple Business only accepts the settings as a managed-preferences payload
  (`com.apple.ManagedClient.preferences`).
- Apple Business approves the login and background items itself, from the
  package record (service label prefix and app bundle ID prefix
  `be.jordythery.applebusinessonboard`). No separate profile is needed.
- Apple Business has no scripts and no custom attributes, so status is only
  available on the Mac (`onboardd status`).
- Apple Business creates no admin account. The user's own account, created
  in Setup Assistant, is the only admin.
- A GitHub release asset URL works as the package URL.

## Launch

- The daemon polls the console user (`SCDynamicStoreCopyConsoleUser`) every
  two seconds.
- When it is `_mbsetupuser`, the daemon runs
  `launchctl asuser <uid> /usr/bin/open -a "Apple Business Onboard.app" --args --mode setup-assistant`.
- The window appears as soon as the package has installed the app, which
  with Apple Business is while Setup Assistant shows the create-account pane.
- If the launch command fails (`launchctl asuser` exits non-zero, for
  example `Failed to get user context: 156: Domain creation with that UID is
  not allowed anymore` on macOS 26.7), the daemon tries again on the next
  poll for as long as the run is active. The first failure is logged, then
  one a minute, in the unified log (category `launch`) and `onboard.log`.
- If the app exits while provisioning is running, the daemon relaunches it,
  at most three times per run. Only a launch that succeeded counts.
- Outside Setup Assistant the daemon launches nothing: a re-run on a Mac that
  is already set up has no window. See "Running again" in
  [Operations.md](Operations.md#running-again).

## Window

- Level `screenSaver + 1` (1001) is sufficient. Override for testing with
  `--window-level <n>`.
- The window is `.titled` with a hidden titlebar, not `.borderless`: a
  borderless window cannot become key and would not receive ⌃⌥⌘Q or ⌘L.
- Setup Assistant draws its card inside a single full-screen window, so there
  is normally no card window to match. When a smaller Setup Assistant window
  exists, the provisioning window matches it; otherwise it is 800×600, centered
  on the primary display.
- A separate borderless window on each display, just below the provisioning
  window, blocks clicks elsewhere. It sits below the menu bar, leaving
  Setup Assistant's accessibility options reachable.
- Geometry is recomputed when screen parameters change.

## Daemon

- The `onboardd` target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`. The
  XPC listener and service must be `nonisolated`: XPC calls them on its own
  queue, and the main-actor isolation check would otherwise crash the daemon
  on every connection.
- The daemon is started on demand through `MachServices` (no `KeepAlive`), so
  each XPC connection from the app can start a new instance. State on disk,
  not process memory, determines what an instance does.
- The LaunchDaemon uses `Program` with an absolute path. `BundleProgram` is
  resolved only for daemons registered with `SMAppService`, not for plists
  installed by a package.

## Logs

- Installomator writes each line to both its standard output and
  `/var/log/Installomator.log`. The daemon copies the standard output to
  `onboard-installomator.log`, and the log panel reads
  `/var/log/Installomator.log`. With the default `LOGGING=REQ`, both get only
  a few lines, such as the start, the result and the exit code; set
  `LOGGING=INFO` in an item's `options` for more.
- MDM activity (`mdmclient`, `com.apple.ManagedClient`) is only in the
  unified log. The log panel's MDM tab shows the last hour of it, and the
  export saves it, with the `profiles` command's entries, as
  `mdm-unified-log.txt`.
