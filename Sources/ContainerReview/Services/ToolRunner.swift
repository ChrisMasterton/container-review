import ContainerReviewCore
import Foundation

enum CommandError: LocalizedError {
    case timedOut(command: String)
    case commandFailed(command: String, detail: String)

    var errorDescription: String? {
        switch self {
        case let .timedOut(command):
            return "\(command) timed out. Try again."
        case let .commandFailed(command, detail):
            return detail.isEmpty ? "\(command) failed" : detail
        }
    }
}

struct CommandOutput: Sendable {
    let stdout: String
    let stderr: String
    let exitStatus: Int32

    func checked(command: String) throws -> String {
        guard exitStatus == 0 else {
            throw CommandError.commandFailed(
                command: command,
                detail: (stderr.isEmpty ? stdout : stderr).trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return stdout
    }
}

enum ToolRunner {
    static func executable(named name: String) -> String {
        ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/usr/sbin"]
            .map { "\($0)/\(name)" }
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? name
    }

    static func run(
        _ executable: String, arguments: [String], mergeOutput: Bool = false,
        timeout: Duration = .seconds(15), logLines: Int? = nil
    ) async throws -> CommandOutput {
        // Blocking pipe I/O belongs off the cooperative executor. A cancelled caller
        // still gets the actual outcome of a mutation already sent to Docker.
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result {
                    var execution = CommandExecution(
                        executable: executable, arguments: arguments, mergeOutput: mergeOutput || logLines != nil
                    )
                    return try execution.collect(timeout: timeout, logLines: logLines)
                })
            }
        }
    }
}
