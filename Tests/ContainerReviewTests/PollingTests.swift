import Foundation
import Testing
@testable import ContainerReview

@Test(arguments: [2, 4]) @MainActor
func pollingRefreshesImmediatelyAndWaitsAfterEveryCompletion(seconds: Int) async {
    var events: [String] = []
    var intervals: [Duration] = []
    await PollingLoop.run(every: .seconds(seconds), sleep: { interval in
        intervals.append(interval)
        events.append("wait")
        if intervals.count == 2 { throw CancellationError() }
    }, refresh: {
        events.append("refresh")
    })
    #expect(events == ["refresh", "wait", "refresh", "wait"])
    #expect(intervals == [.seconds(seconds), .seconds(seconds)])
}

@Test(.timeLimit(.minutes(1))) @MainActor
func cancellingPollingDoesNotAbandonAnInFlightRefresh() async {
    var continuation: CheckedContinuation<Void, Never>?
    var started: CheckedContinuation<Void, Never>?
    var events: [String] = []
    let polling = Task {
        await PollingLoop.run(every: .seconds(4), sleep: { _ in
            events.append("wait")
            try Task.checkCancellation()
        }, refresh: {
            events.append("started")
            await withCheckedContinuation {
                continuation = $0
                started?.resume()
            }
            events.append("completed")
        })
    }
    await withCheckedContinuation { started = $0 }
    polling.cancel()
    continuation?.resume()
    await polling.value
    #expect(events == ["started", "completed", "wait"])
}
