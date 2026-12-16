import Foundation
import Testing
@testable import ContainerReview

@Test(.timeLimit(.minutes(1))) func commandDrainsBothPipesBeyondTheirCapacity() async throws {
    let output = try await ToolRunner.run("/bin/sh", arguments: ["-c",
        "head -c 1048576 /dev/zero; head -c 1048576 /dev/zero >&2"
    ])
    #expect(output.exitStatus == 0)
    #expect(output.stdout.utf8.count == 1_048_576)
    #expect(output.stderr.utf8.count == 1_048_576)
}

@Test func mergedLogsRetainBothStreamsAndFailuresStayFailures() async throws {
    let output = try await ToolRunner.run("/bin/sh", arguments: ["-c",
        "echo normal; echo diagnostic >&2; exit 7"
    ], mergeOutput: true)
    #expect(output.stdout == "normal\ndiagnostic\n")
    #expect(output.exitStatus == 7)
    #expect(throws: CommandError.self) { try output.checked(command: "test") }
}

@Test func malformedDockerRecordsCannotBecomeAnEmptyOrPartialSuccess() throws {
    let valid = #"{"ID":"container-a","State":"running","Names":"a"}"#
    #expect(try DockerRunner.parseContainers("").isEmpty)
    #expect(try DockerRunner.parseContainers(valid).first?.id == "container-a")
    for invalid in ["not json", #"{"ID":"","State":"running"}"#, #"{"ID":"a"}"#] {
        #expect(throws: (any Error).self) { try DockerRunner.parseContainers(valid + "\n" + invalid) }
    }
}

@Test func stopVerificationUsesDockersRunningFlag() throws {
    let json = #"{"Id":"a","Created":"today","Image":"image","Config":{},"State":{"Running":true,"Status":"paused"},"Mounts":[]}"#
    let record = try JSONDecoder().decode(DockerInspectRecord.self, from: Data(json.utf8))
    #expect(record.detail.isRunning)
    #expect(record.detail.stateLabel == "Paused")
}

@Test func publishedPortIdentityIsStableAndUDPIsNotAnHTTPAction() {
    let first = PortMapping(containerPort: "80/tcp", host: "::1", hostPort: "8080")
    let refreshed = PortMapping(containerPort: "80/tcp", host: "::1", hostPort: "8080")
    #expect(first == refreshed)
    #expect(first.url?.absoluteString == "http://[::1]:8080")
    #expect(PortMapping(containerPort: "53/udp", host: "127.0.0.1", hostPort: "5353").url == nil)
}

@Test(.timeLimit(.minutes(1))) func cancellingACommandCallerStillReturnsTheCommandOutcome() async throws {
    let command = Task {
        try await ToolRunner.run("/bin/sh", arguments: ["-c", "echo completed; echo diagnostic >&2; exit 7"])
    }
    command.cancel()
    let output = try await command.value
    #expect(output.stdout == "completed\n")
    #expect(output.stderr == "diagnostic\n")
    #expect(output.exitStatus == 7)
}

@Test func processLaunchFailuresRemainThrownErrors() async {
    await #expect(throws: (any Error).self) {
        try await ToolRunner.run("/container-review-does-not-exist", arguments: [])
    }
}

@Test(.timeLimit(.minutes(1))) func deadlinesReapCommandsWithOpenOrClosedPipes() async throws {
    for script in ["trap '' TERM; exec /bin/sleep 10", "exec 1>&- 2>&-; exec /bin/sleep 10"] {
        let start = ContinuousClock.now
        do {
            _ = try await ToolRunner.run("/bin/sh", arguments: ["-c", script], timeout: .milliseconds(120))
            Issue.record("Expected a deadline failure")
        } catch CommandError.timedOut(let command) {
            #expect(command == "sh")
        }
        #expect(ContinuousClock.now - start < .seconds(3))
    }
}

@Test func dockerSnapshotKeepsStructuredLabelsAndGroupsBindings() throws {
    let record = #"{"ID":"a","State":"running","Names":"demo","Ports":"127.0.0.1:8080->80/tcp, 127.0.0.1:8081->80/tcp","Labels":{"com.docker.compose.project":"demo","com.docker.compose.service":"web","com.docker.compose.project.working_dir":"/tmp/My \"app\", x=y"}}"#
    let inventory = try ContainerInventory(DockerRunner.parseContainers(record))
    let project = try #require(inventory.projects.first)
    #expect(project.workingDirectory == #"/tmp/My "app", x=y"#)
    #expect(project.endpointsByContainer["a"]?.map(\.hostPort) == [8080, 8081])
    #expect(inventory.containersByID["a"]?.composeWorkingDirectory == project.workingDirectory)
    #expect(inventory.projectsByID[project.id] == project)
    #expect(project.runningCount == 1)
}

@Test func snapshotOutputIsCappedWhileBothLogStreamsAreDrained() async throws {
    let output = try await ToolRunner.run("/bin/sh", arguments: [
        "-c", "head -c 2097152 /dev/zero; printf 'end\\n' >&2"
    ], logLines: 100)
    #expect(output.exitStatus == 0)
    #expect(output.stdout.contains("truncated"))
    #expect(output.stdout.utf8.count < 66_000)
    #expect(output.stdout.hasSuffix("end\n"))
}

@Test func inheritedPipesDoNotHideTheDirectChildOutcome() async throws {
    let output = try await ToolRunner.run("/bin/sh", arguments: [
        "-c", "/bin/sleep 2 & printf completed; printf diagnostic >&2; exit 7"
    ], timeout: .milliseconds(600))
    #expect(output.exitStatus == 7)
    #expect(output.stdout == "completed")
    #expect(output.stderr == "diagnostic")
}

@Test func dockerStopRespectsGraceAndBoundsIndefiniteWaits() throws {
    let json = #"{"Id":"a","Created":"today","Image":"image","Config":{"StopTimeout":90},"State":{"Running":true},"Mounts":[]}"#
    let record = try JSONDecoder().decode(DockerInspectRecord.self, from: Data(json.utf8))
    #expect(DockerRunner.stopDeadline(graceSeconds: record.config.stopTimeout) == .seconds(105))
    #expect(DockerRunner.stopDeadline(graceSeconds: nil) == .seconds(45))
    #expect(DockerRunner.stopDeadline(graceSeconds: -1) == .seconds(45))
    #expect(DockerRunner.stopDeadline(graceSeconds: Int.max) == .seconds(300))
}

@Test func bothShellEntryPointsRequireAnExistingDirectory() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    let file = directory.appendingPathComponent("file")
    try Data().write(to: file)
    #expect(ShellLauncher.directory(for: directory.path)?.path == directory.path)
    #expect(ShellLauncher.directory(for: file.path) == nil)
    #expect(ShellLauncher.directory(for: directory.appendingPathComponent("missing").path) == nil)
    #expect(ShellLauncher.directory(for: nil) == nil)
}
