/// Identifiers shared by the daemon, agent and app.
public enum ServiceIdentity {
    public static let bundleIdentifier = "be.jordythery.applebusinessonboard"

    /// The daemon's code-signing identifier. Set by build-pkg.sh with
    /// `codesign --identifier` and required by the XPC check; keep both in step.
    public static let daemonSigningIdentifier = "be.jordythery.applebusinessonboard.daemon"
    public static let daemonLabel = "be.jordythery.applebusinessonboard.daemon"
    public static let agentLabel = "be.jordythery.applebusinessonboard.agent"

    /// The daemon's Mach service.
    public static let machServiceName = "be.jordythery.applebusinessonboard.xpc"

    /// Where the package installs the app.
    public static let installedAppPath = "/Applications/Utilities/Apple Business Onboard.app"

    /// Preference domain, read only from /Library/Managed Preferences.
    public static let preferencesDomain = "be.jordythery.applebusinessonboard"
}
