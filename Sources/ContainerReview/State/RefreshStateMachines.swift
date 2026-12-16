import Foundation

enum RefreshSource: Equatable {
    case containers
    case ports

    init(mode: ReviewMode) {
        self = mode == .ports ? .ports : .containers
    }
}

/// Owns the shared task as well as its phase, so callers can only join real work.
enum ActiveRefreshState {
    case idle
    case scheduled(Task<Void, Never>)
    case refreshing(RefreshSource, Task<Void, Never>)

    var task: Task<Void, Never>? {
        switch self {
        case .idle: nil
        case let .scheduled(task), let .refreshing(_, task): task
        }
    }

    var source: RefreshSource? {
        guard case let .refreshing(source, _) = self else { return nil }
        return source
    }

    var isRefreshing: Bool { source != nil }

    mutating func schedule(_ task: Task<Void, Never>) {
        guard case .idle = self else { return }
        self = .scheduled(task)
    }

    mutating func start(source: RefreshSource) {
        guard case let .scheduled(task) = self else { return }
        self = .refreshing(source, task)
    }

    /// A repeated request for the same source joins this pass rather than queuing another.
    mutating func nextPass(activeSource: RefreshSource, stopRequested: Bool) -> Bool {
        guard case let .refreshing(source, task) = self,
              !stopRequested, source != activeSource else { return false }
        self = .refreshing(activeSource, task)
        return true
    }

    mutating func finish() { self = .idle }
}

enum ContainerStopState: Equatable {
    case idle
    case waitingForRefresh(containerID: String)
    case stopping(containerID: String)
    case verifying(containerID: String)
    case reloading(containerID: String)

    var isStopping: Bool {
        if case .idle = self { return false }
        return true
    }

    mutating func request(containerID: String) -> Bool {
        guard case .idle = self else { return false }
        self = .waitingForRefresh(containerID: containerID)
        return true
    }

    mutating func refreshFinished() {
        guard case let .waitingForRefresh(id) = self else { return }
        self = .stopping(containerID: id)
    }

    mutating func beginVerification() {
        guard case let .stopping(id) = self else { return }
        self = .verifying(containerID: id)
    }

    mutating func verificationSucceeded() {
        guard case let .verifying(id) = self else { return }
        self = .reloading(containerID: id)
    }

    mutating func finish() { self = .idle }
}

enum PollingState {
    case refreshing
    case waiting
    case stopped

    mutating func refreshed() {
        guard case .refreshing = self else { return }
        self = .waiting
    }

    mutating func woke(isCancelled: Bool) {
        guard case .waiting = self else { return }
        self = isCancelled ? .stopped : .refreshing
    }

    mutating func stop() { self = .stopped }
}

/// Each SwiftUI task owns a separate loop. Cancelling one cannot reset a newer loop.
@MainActor
enum PollingLoop {
    static func run(
        every interval: Duration,
        sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        refresh: () async -> Void
    ) async {
        var state: PollingState = Task.isCancelled ? .stopped : .refreshing
        while true {
            switch state {
            case .refreshing:
                await refresh()
                state.refreshed()
            case .waiting:
                do {
                    try await sleep(interval)
                    state.woke(isCancelled: Task.isCancelled)
                } catch {
                    state.stop()
                }
            case .stopped:
                return
            }
        }
    }
}
