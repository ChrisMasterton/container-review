import Testing
@testable import ContainerReviewCore

@Test func ghosttyLaunchUsesPerSurfaceInitialWorkingDirectory() {
    #expect(GhosttyLaunchCommand.appleScript.contains("set initial working directory of cfg to targetDirectory"))
    #expect(GhosttyLaunchCommand.appleScript.contains("set win to new window with configuration cfg"))
}

@Test func ghosttyLaunchPassesDirectoryAsAnArgumentWithoutInterpolation() {
    let path = #"/Users/chris/Projects/Project \"Quoted\""#
    let arguments = GhosttyLaunchCommand.arguments(workingDirectory: path)

    #expect(arguments == ["-e", GhosttyLaunchCommand.appleScript, "--", path])
    #expect(!GhosttyLaunchCommand.appleScript.contains(path))
}
