public enum GhosttyLaunchCommand {
    public static let appleScript = """
    on run argv
        set targetDirectory to item 1 of argv
        tell application id "com.mitchellh.ghostty"
            set cfg to new surface configuration
            set initial working directory of cfg to targetDirectory
            set win to new window with configuration cfg
            focus terminal 1 of selected tab of win
        end tell
    end run
    """

    public static func arguments(workingDirectory: String) -> [String] {
        ["-e", appleScript, "--", workingDirectory]
    }
}
