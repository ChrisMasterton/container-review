import Foundation

struct CommandExecution {
    enum State {
        case prepared(Process, stdout: Pipe, stderr: Pipe?)
        case running(Process)
        case exited(Int32)
        case completed(CommandOutput)
        case launchFailed
    }

    private(set) var state: State

    init(executable: String, arguments: [String], mergeOutput: Bool) {
        let process = Process()
        let isAbsolute = executable.hasPrefix("/")
        process.executableURL = URL(fileURLWithPath: isAbsolute ? executable : "/usr/bin/env")
        process.arguments = isAbsolute ? arguments : [executable] + arguments
        let stdout = Pipe()
        let stderr = mergeOutput ? nil : Pipe()
        process.standardOutput = stdout
        process.standardError = stderr ?? stdout
        state = .prepared(process, stdout: stdout, stderr: stderr)
    }

    mutating func launch() throws -> (stdout: FileHandle, stderr: FileHandle?) {
        guard case let .prepared(process, stdout, stderr) = state else {
            preconditionFailure("A command can only launch once.")
        }
        do {
            try process.run()
            state = .running(process)
            return (stdout.fileHandleForReading, stderr?.fileHandleForReading)
        } catch {
            state = .launchFailed
            throw error
        }
    }

    mutating func waitForExit() {
        guard case let .running(process) = state else {
            preconditionFailure("Only a running command can be awaited.")
        }
        process.waitUntilExit()
        state = .exited(process.terminationStatus)
    }

    /// Only long-lived log following terminates its subprocess on cancellation.
    func streamMergedOutput(from reader: FileHandle, receive: @MainActor (Data) -> Void) async throws -> CommandOutput {
        guard case let .running(process) = state else {
            preconditionFailure("Only a running command can stream output.")
        }
        return try await withTaskCancellationHandler {
            var diagnostic = Data()
            while !Task.isCancelled {
                let chunk = await Task.detached { reader.availableData }.value
                guard !chunk.isEmpty, !Task.isCancelled else { break }
                diagnostic.append(chunk)
                if diagnostic.count > 4096 { diagnostic = Data(diagnostic.suffix(4096)) }
                await receive(chunk)
            }
            await Task.detached { process.waitUntilExit() }.value
            try Task.checkCancellation()
            return CommandOutput(
                stdout: String(decoding: diagnostic, as: UTF8.self),
                stderr: "",
                exitStatus: process.terminationStatus
            )
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
    }

    mutating func complete(stdout: Data, stderr: Data) -> CommandOutput {
        guard case let .exited(status) = state else {
            preconditionFailure("A command must exit and drain its streams before completing.")
        }
        let output = CommandOutput(
            stdout: String(decoding: stdout, as: UTF8.self),
            stderr: String(decoding: stderr, as: UTF8.self),
            exitStatus: status
        )
        state = .completed(output)
        return output
    }
}
