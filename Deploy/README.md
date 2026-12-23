# Deploy

| File | Purpose |
|---|---|
| `be.jordythery.applebusinessonboard.mobileconfig` | Starter settings profile. Edit it before you upload it: see below. |
| `be.jordythery.applebusinessonboard.plist` | The same settings as a bare plist, to read and edit |
| `be.jordythery.applebusinessonboard.example.mobileconfig` | Every key, as a profile |
| `be.jordythery.applebusinessonboard.example.plist` | Every key, with its default and effect in a comment |

Both `.mobileconfig` files are generated from their `.plist` by
`Scripts/make-example-profile.sh`. Edit the `.plist`, then run the script;
do not edit a `.mobileconfig` directly.

## Uploading the settings profile

In Apple Business, add a **custom configuration** to a **device Blueprint**
and upload the `.mobileconfig`.

- The settings are wrapped in a managed-preferences payload
  (`com.apple.ManagedClient.preferences`), the only format Apple Business
  accepts. macOS writes them to
  `/Library/Managed Preferences/be.jordythery.applebusinessonboard.plist`,
  which is the only place the daemon reads them.
- `onboardd validate-config --path` reads a `.mobileconfig` as well as a bare
  `.plist`, so you can check the file you upload.

As shipped, the starter profile installs Google Chrome, Slack, Zoom and
1Password, replaces the Dock, and has placeholder organization values
(Contoso, `example.com`, a wallpaper under
`/Library/Application Support/Contoso/`). Edit the `.plist` first, then wrap
and validate it as in [Getting started](../Docs/GettingStarted.md#2-configure-in-dry-run).

The every-key example, `be.jordythery.applebusinessonboard.example.mobileconfig`,
is safe to deploy as a test: its items are optional and `requireADE` is off. A
path-based `script` item and the wallpaper `sha256` are commented out, because
they need files that do not exist on a new Mac.

The login and background items need no profile: approve them on the package
record in Apple Business. See [`../Docs/Operations.md`](../Docs/Operations.md)
for the full deployment.
