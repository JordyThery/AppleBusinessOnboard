# Roadmap

Planned:

- **Provisioning in a signed-in user's session.** When a slow download lets
  the user finish Setup Assistant and reach the desktop before provisioning
  is done, show the provisioning window in their session instead of leaving
  the run without a window. Provisioning must then show before onboarding, so
  the user sees the apps arrive before the guide starts.
  [`Design/provisioning-in-user-session.md`](Design/provisioning-in-user-session.md)
  describes the options.

Maybe later:

- Other onboarding steps while an optional step waits (an idea, not planned):
  the waiting step keeps its countdown and an "Add now" button that goes
  ahead with the apps already installed, the rest of the guide stays usable,
  and the completion marker waits until that step ends. Required steps would
  still hold the guide.
