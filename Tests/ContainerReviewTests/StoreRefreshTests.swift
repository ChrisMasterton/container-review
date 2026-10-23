import ContainerReviewCore
import Foundation
import Testing
@testable import ContainerReview

@Test(.timeLimit(.minutes(1))) @MainActor func switchingToPortsDuringDockerRefreshLoadsTheNewView() async throws {
    var firstRequest: CheckedContinuation<[ContainerSummary], Never>?
    var started: CheckedContinuation<Void, Never>?
    var portLoads = 0
    let listener = try #require(LsofListenParser.parse("""
    COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME
    example 123 test 7u IPv4 0x123 0t0 TCP 127.0.0.1:8080 (LISTEN)
    """).first)
    let store = ContainerStore(loadContainers: {
        await withCheckedContinuation {
            firstRequest = $0
            started?.resume()
        }
    }, loadPortListeners: {
        portLoads += 1
        return [listener]
    })
    let dockerRefresh = Task { await store.refreshActive() }
    await withCheckedContinuation { started = $0 }

    store.mode = .ports
    // Release the old list after this actor reaches the new view's refresh call.
    let release = Task { firstRequest?.resume(returning: []) }
    await store.refreshActive()
    await release.value
    await dockerRefresh.value

    #expect(portLoads == 1)
    #expect(store.portListeners == [listener])
    #expect(!store.isRefreshing)
}
