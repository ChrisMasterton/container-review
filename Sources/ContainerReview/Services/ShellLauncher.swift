import ContainerReviewCore
import Foundation

enum ShellLauncher {
    static func directory(for path: String?) -> URL? {
        guard let path = WorkingDirectoryPath.normalized(from: path) else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    static func open(_ directory: URL) async throws {
        let output = try await ToolRunner.run(
            "/usr/bin/osascript", arguments: GhosttyLaunchCommand.arguments(workingDirectory: directory.path),
            timeout: .seconds(60)
        )
        _ = try output.checked(command: "Open Ghostty")
    }
}
