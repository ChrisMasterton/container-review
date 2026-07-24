import Foundation
import Testing
@testable import ContainerReviewCore

@Test func workingDirectoryPathNormalizesAbsolutePaths() {
    #expect(WorkingDirectoryPath.normalized(from: " /Users/chris/Projects/example/../container-review \n")
        == "/Users/chris/Projects/container-review")
}

@Test func workingDirectoryPathPreservesSpacesWithinPath() {
    #expect(WorkingDirectoryPath.normalized(from: "/Users/chris/My Projects/container-review")
        == "/Users/chris/My Projects/container-review")
}

@Test func workingDirectoryPathRejectsMissingAndRelativePaths() {
    #expect(WorkingDirectoryPath.normalized(from: nil) == nil)
    #expect(WorkingDirectoryPath.normalized(from: "   ") == nil)
    #expect(WorkingDirectoryPath.normalized(from: "Projects/container-review") == nil)
}

@Test func workingDirectoryPathExpandsHomeDirectory() {
    let expected = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Projects/container-review", isDirectory: true)
        .standardizedFileURL
        .path

    #expect(WorkingDirectoryPath.normalized(from: "~/Projects/container-review") == expected)
}
