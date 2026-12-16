import Darwin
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
    private let command: String

    init(executable: String, arguments: [String], mergeOutput: Bool) {
        let tool = (executable as NSString).lastPathComponent
        command = tool == "docker" ? "docker " + (arguments.first ?? "") : tool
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

    /// Drain both pipes on one worker. Polling also bounds the wait when the
    /// process closes its pipes early or a descendant inherits a write end.
    mutating func collect(timeout: Duration, logLines: Int?) throws -> CommandOutput {
        let deadline = ContinuousClock.now + timeout
        let readers = try launch()
        guard case let .running(process) = state else { preconditionFailure() }
        let handles = [readers.stdout, readers.stderr].compactMap { $0 }
        defer {
            for handle in handles { try? handle.close() }
        }
        var pipes = handles.map { pollfd(fd: $0.fileDescriptor, events: Int16(POLLIN), revents: 0) }
        var stdout = Data()
        var stderr = Data()
        var tail = logLines.map { LogTail(limit: $0) }
        var buffer = [UInt8](repeating: 0, count: 32 * 1024)
        do {
            while process.isRunning || pipes.contains(where: { $0.fd >= 0 }) {
                if ContinuousClock.now >= deadline {
                    throw CommandError.timedOut(command: command)
                }
                let count = nfds_t(pipes.count)
                // Once the direct child has exited, drain queued bytes without
                // waiting for unrelated descendants to close inherited pipes.
                let exited = !process.isRunning
                let ready = poll(&pipes, count, exited ? 0 : 25)
                if exited && ready == 0 { break }
                if ready < 0 {
                    if errno == EINTR { continue }
                    throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                }
                for index in pipes.indices where pipes[index].revents != 0 {
                    let bytes = read(pipes[index].fd, &buffer, buffer.count)
                    if bytes < 0 {
                        if errno == EINTR || errno == EAGAIN { continue }
                        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
                    } else if bytes == 0 {
                        pipes[index].fd = -1
                    } else if index == 1 {
                        stderr.append(buffer, count: bytes)
                    } else if tail != nil {
                        tail?.append(Data(buffer.prefix(bytes)))
                    } else {
                        stdout.append(buffer, count: bytes)
                    }
                }
            }
        } catch {
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            process.waitUntilExit()
            throw error
        }
        process.waitUntilExit()
        state = .exited(process.terminationStatus)
        return complete(stdout: tail?.text ?? String(decoding: stdout, as: UTF8.self), stderr: stderr)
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

    private mutating func complete(stdout: String, stderr: Data) -> CommandOutput {
        guard case let .exited(status) = state else {
            preconditionFailure("A command must exit and drain its streams before completing.")
        }
        let output = CommandOutput(
            stdout: stdout,
            stderr: String(decoding: stderr, as: UTF8.self),
            exitStatus: status
        )
        state = .completed(output)
        return output
    }
}
