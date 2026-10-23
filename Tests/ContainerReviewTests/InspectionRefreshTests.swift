import Foundation
import Testing
@testable import ContainerReview

@Test(.timeLimit(.minutes(1)), arguments: [false, true]) @MainActor
func changingLogTailDuringARequestLoadsTheLatestTail(firstRequestFails: Bool) async throws {
    let loader = HeldLogLoader()
    let inspection = ContainerInspection(id: "original-container", loadLogs: loader.load)
    let firstRefresh = Task { await inspection.refreshLogs() }
    await loader.waitForFirstRequest()

    // SwiftUI cancels the old .task when the Stepper changes its task ID.
    firstRefresh.cancel()
    inspection.tailLines = 500
    await inspection.refreshLogs()
    inspection.tailLines = 1000
    await inspection.refreshLogs()
    #expect(loader.requests.map(\.tail) == [200])

    loader.finishFirstRequest(failing: firstRequestFails)
    await firstRefresh.value
    #expect(loader.requests.map(\.tail) == [200, 1000])
    #expect(loader.requests.allSatisfy { $0.id == "original-container" })
    #expect(inspection.logs == "1000 log lines for original-container")
    #expect(inspection.logsError == nil)
    #expect(!inspection.isLoadingLogs)
}

@Test(.timeLimit(.minutes(1))) @MainActor func containerStateRefreshDuringInspectionDoesNotLeaveOldDetails() async throws {
    let running = try inspectionDetail(state: "running", isRunning: true)
    let stopped = try inspectionDetail(state: "exited", isRunning: false)
    var requests: [String] = []
    var firstRequest: CheckedContinuation<ContainerDetail, Never>?
    var started: CheckedContinuation<Void, Never>?
    let inspection = ContainerInspection(id: "original-container", loadDetails: { id in
        requests.append(id)
        if requests.count > 1 { return stopped }
        return await withCheckedContinuation {
            firstRequest = $0
            started?.resume()
        }
    })
    let firstRefresh = Task { await inspection.refreshDetails() }
    await withCheckedContinuation { started = $0 }

    // A changed list state restarts ContainerInspectionView's task while inspect is pending.
    firstRefresh.cancel()
    await inspection.refreshDetails()
    await inspection.refreshDetails()
    firstRequest?.resume(returning: running)
    await firstRefresh.value

    #expect(requests == ["original-container", "original-container"])
    #expect(inspection.detail == stopped)
    #expect(inspection.detailError == nil)
    #expect(!inspection.isLoadingDetail)
}

private func inspectionDetail(state: String, isRunning: Bool) throws -> ContainerDetail {
    let json = """
    {"Id":"original-container","Created":"today","Image":"image","Config":{},"State":{"Running":\(isRunning),"Status":"\(state)"},"Mounts":[]}
    """
    return try JSONDecoder().decode(DockerInspectRecord.self, from: Data(json.utf8)).detail
}

@MainActor private final class HeldLogLoader {
    private(set) var requests: [(id: String, tail: Int)] = []
    private var firstRequest: CheckedContinuation<String, any Error>?
    private var started: CheckedContinuation<Void, Never>?

    func load(id: String, tail: Int) async throws -> String {
        requests.append((id, tail))
        guard requests.count == 1 else { return "\(tail) log lines for \(id)" }
        return try await withCheckedThrowingContinuation { continuation in
            firstRequest = continuation
            started?.resume()
            started = nil
        }
    }

    func waitForFirstRequest() async {
        if firstRequest != nil { return }
        await withCheckedContinuation { started = $0 }
    }

    func finishFirstRequest(failing: Bool) {
        if failing {
            firstRequest?.resume(throwing: CommandError.commandFailed(command: "logs", detail: "Temporarily unavailable"))
        } else {
            firstRequest?.resume(returning: "200 log lines for original-container")
        }
        firstRequest = nil
    }
}
