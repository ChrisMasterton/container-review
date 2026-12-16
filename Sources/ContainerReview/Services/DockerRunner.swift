import ContainerReviewCore
import Foundation

enum DockerRunner {
    static var docker: String {
        ToolRunner.executable(named: "docker")
    }

    // Ask for individual values. Docker's .Labels display string cannot represent
    // commas in a working directory unambiguously.
    static let listFormat = #"""
    {"ID":{{json .ID}},"Names":{{json .Names}},"Image":{{json .Image}},"Ports":{{json .Ports}},
    "RunningFor":{{json .RunningFor}},"Status":{{json .Status}},"State":{{json .State}},
    "Labels":{"com.docker.compose.project":{{json (.Label "com.docker.compose.project")}},
    "com.docker.compose.service":{{json (.Label "com.docker.compose.service")}},
    "com.docker.compose.project.working_dir":{{json (.Label "com.docker.compose.project.working_dir")}}}}
    """#.replacingOccurrences(of: "\n", with: "")

    static func listContainers() async throws -> [ContainerSummary] {
        let output = try await ToolRunner.run(docker, arguments: [
            "ps", "--all", "--no-trunc", "--size=false", "--format", listFormat
        ])
        return try parseContainers(output.checked(command: "docker ps"))
    }

    static func parseContainers(_ output: String) throws -> [ContainerSummary] {
        let decoder = JSONDecoder()
        return try output.split(separator: "\n").map {
            let record = try decoder.decode(DockerPSRecord.self, from: Data($0.utf8))
            guard !record.id.isEmpty else {
                throw CommandError.commandFailed(command: "docker ps", detail: "Docker returned a container without an ID.")
            }
            return record.summary
        }
    }

    static func inspect(id: String) async throws -> ContainerDetail {
        try await inspectRecord(id: id).detail
    }

    private static func inspectRecord(id: String) async throws -> DockerInspectRecord {
        let output = try await ToolRunner.run(docker, arguments: ["inspect", id])
        let records = try JSONDecoder().decode([DockerInspectRecord].self, from: Data(try output.checked(command: "docker inspect").utf8))
        guard let record = records.first else {
            throw CommandError.commandFailed(command: "docker inspect \(id)", detail: "No inspect record returned.")
        }
        return record
    }

    static func logs(id: String, tailLines: Int) async throws -> String {
        let output = try await ToolRunner.run(docker, arguments: logArguments(id: id, tailLines: tailLines), logLines: tailLines)
        return try output.checked(command: "docker logs")
    }

    static func followLogs(id: String, tailLines: Int, receive: @MainActor (Data) -> Void) async throws {
        try Task.checkCancellation()
        var execution = CommandExecution(
            executable: docker,
            arguments: logArguments(id: id, tailLines: tailLines, follow: true),
            mergeOutput: true
        )
        let (reader, _) = try execution.launch()
        let output = try await execution.streamMergedOutput(from: reader, receive: receive)
        _ = try output.checked(command: "docker logs")
    }

    private static func logArguments(id: String, tailLines: Int, follow: Bool = false) -> [String] {
        ["logs", "--tail", String(tailLines), "--timestamps"] + (follow ? ["--follow", id] : [id])
    }

    static func stopDeadline(graceSeconds: Int?) -> Duration {
        // Allow Docker time to finish the configured graceful shutdown. Keep
        // the client bounded even when the daemon allows an infinite wait.
        guard let graceSeconds, graceSeconds >= 0 else { return .seconds(45) }
        return .seconds(max(45, min(285, graceSeconds) + 15))
    }

    static func sendStop(id: String) async throws {
        let grace: Int?
        do {
            grace = try await inspectRecord(id: id).config.stopTimeout
        } catch CommandError.timedOut {
            throw CommandError.commandFailed(command: "docker inspect", detail: "Inspection timed out. Stop was not sent.")
        }
        let output = try await ToolRunner.run(docker, arguments: ["stop", id], timeout: stopDeadline(graceSeconds: grace))
        _ = try output.checked(command: "docker stop")
    }

    static func verifyStopped(id: String) async throws -> ContainerDetail {
        let detail = try await inspect(id: id)
        if detail.isRunning {
            throw CommandError.commandFailed(
                command: "docker stop \(id)",
                detail: "Container \(detail.shortID) is still \(detail.stateLabel)."
            )
        }
        return detail
    }
}
