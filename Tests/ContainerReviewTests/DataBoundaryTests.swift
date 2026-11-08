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
