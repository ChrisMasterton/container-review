import Foundation
import Testing
@testable import ContainerReview

@Test func streamedTailKeepsTheLatestLinesAcrossUTF8AndNewlineBoundaries() {
    var tail = LogTail(limit: 2)
    tail.append(Data("old\n\ncaf".utf8) + Data([0xc3]))
    tail.append(Data([0xa9]) + Data("\nnext".utf8))
    #expect(tail.text == "café\nnext")
    tail.append(Data("\n\n".utf8))
    #expect(tail.text == "next\n\n")
}

@Test(.timeLimit(.minutes(1))) @MainActor
func replacingAndDisablingFollowReapsItsProcessAndRetainsTheCurrentTail() async throws {
    var children: [Process] = []
    let inspection = ContainerInspection(id: "original-container", streamLogs: { id, tail, receive in
        #expect(id == "original-container")
        #expect(children.allSatisfy { !$0.isRunning })
        var execution = CommandExecution(executable: "/bin/sh", arguments: [
            "-c", "printf 'stdout-%s\\n' \"$1\"; printf 'stderr-%s\\n' \"$1\" >&2; exec /bin/sleep 30",
            "sh", String(tail)
        ], mergeOutput: true)
        let (reader, _) = try execution.launch()
        if case let .running(process) = execution.state { children.append(process) }
        _ = try await execution.streamMergedOutput(from: reader, receive: receive)
    })
    inspection.followLogs = true
    let first = try #require(inspection.logFollowRequest(containerState: "running"))
    let initial = Task { await inspection.follow(first) }
    defer { initial.cancel() }
    try await waitForLogs(inspection, endingIn: "stderr-200\n")
    #expect(inspection.logs == "stdout-200\nstderr-200\n")

    inspection.tailLines = 250
    let updated = try #require(inspection.logFollowRequest(containerState: "running"))
    let replacement = Task { await inspection.follow(updated) }
    defer { replacement.cancel() }
    try await waitForLogs(inspection, endingIn: "stderr-250\n")
    await initial.value
    #expect(children.count == 2)
    #expect(children.first?.isRunning == false)

    inspection.followLogs = false
    await replacement.value
    #expect(children.allSatisfy { !$0.isRunning })
    #expect(inspection.logs == "stdout-250\nstderr-250\n")
    #expect(inspection.logsError == nil)
}

@MainActor
private func waitForLogs(_ inspection: ContainerInspection, endingIn suffix: String) async throws {
    let deadline = ContinuousClock.now + .seconds(5)
    while !inspection.logs.hasSuffix(suffix), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(10))
    }
    try #require(inspection.logs.hasSuffix(suffix))
}
