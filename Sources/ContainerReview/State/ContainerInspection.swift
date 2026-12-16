import Combine
import ContainerReviewCore
import Foundation

struct LogFollowRequest: Equatable {
    let revision: UUID
    let tailLines: Int
    let canStream: Bool
}

@MainActor
final class ContainerInspection: ObservableObject {
    typealias StreamLogs = (String, Int, @MainActor (Data) -> Void) async throws -> Void

    let id: String
    @Published private(set) var detailState: DetailRefreshState = .idle(.unloaded)
    @Published private(set) var logsState: LogRefreshState = .idle(.unloaded)
    @Published private(set) var followingState: LogFollowingState = .off
    @Published var tailLines: Int
    private let loadLogs: (String, Int) async throws -> String
    private let loadDetails: (String) async throws -> ContainerDetail
    private let streamLogs: StreamLogs
    private var logSnapshotTask: Task<Void, Never>?
    private var logFollowTask: (id: UUID, task: Task<Void, Never>)?

    var detail: ContainerDetail? { detailState.snapshot.value }
    var detailError: String? { detailState.snapshot.error }
    var logs: String { logsState.snapshot.value ?? "" }
    var logsError: String? { logsState.snapshot.error }
    var isLoadingDetail: Bool { detailState.isLoading }
    var isLoadingLogs: Bool { logsState.isLoading }
    var followLogs: Bool {
        get { followingState.isEnabled }
        set {
            followingState.setEnabled(newValue)
            if !newValue { logFollowTask?.task.cancel() }
        }
    }

    init(
        id: String,
        tailLines: Int = 200,
        loadLogs: @escaping (String, Int) async throws -> String = { try await DockerRunner.logs(id: $0, tailLines: $1) },
        loadDetails: @escaping (String) async throws -> ContainerDetail = { try await DockerRunner.inspect(id: $0) },
        streamLogs: @escaping StreamLogs = { try await DockerRunner.followLogs(id: $0, tailLines: $1, receive: $2) }
    ) {
        self.id = id
        self.tailLines = tailLines
        self.loadLogs = loadLogs
        self.loadDetails = loadDetails
        self.streamLogs = streamLogs
    }

    func refreshDetails() async {
        guard detailState.request() else { return }
        while detailState.isLoading {
            let result: Result<ContainerDetail, any Error>
            do { result = .success(try await loadDetails(id)) }
            catch { result = .failure(error) }
            detailState.complete(result)
        }
    }

    func refreshLogs() async {
        if followLogs {
            followingState.restart()
            return
        }
        if let follower = logFollowTask?.task {
            follower.cancel()
            await follower.value
        }
        guard !followLogs, logsState.request(tail: tailLines) else { return }
        let snapshot = Task {
            defer { logSnapshotTask = nil }
            while let requestedTail = logsState.requestedTail {
                let result: Result<String, any Error>
                do { result = .success(try await loadLogs(id, requestedTail)) }
                catch { result = .failure(error) }
                logsState.complete(result, currentTail: followLogs ? requestedTail : tailLines)
            }
        }
        logSnapshotTask = snapshot
        await snapshot.value
    }

    func logFollowRequest(containerState: String) -> LogFollowRequest? {
        guard case let .following(revision) = followingState else { return nil }
        return LogFollowRequest(
            revision: revision,
            tailLines: tailLines,
            canStream: ContainerRuntime(containerState).canStreamLogs
        )
    }

    func follow(_ request: LogFollowRequest) async {
        guard isCurrent(request) else { return }
        let previous = logFollowTask?.task
        previous?.cancel()
        let snapshot = logSnapshotTask
        let workerID = UUID()
        let worker = Task {
            // Reap the old Docker process before opening the replacement stream.
            await previous?.value
            await snapshot?.value
            guard isCurrent(request) else { return }
            await readFollowRequest(request)
        }
        logFollowTask = (workerID, worker)
        await withTaskCancellationHandler {
            await worker.value
        } onCancel: {
            worker.cancel()
        }
        if logFollowTask?.id == workerID { logFollowTask = nil }
    }

    private func isCurrent(_ request: LogFollowRequest) -> Bool {
        !Task.isCancelled && followingState == .following(request.revision) && tailLines == request.tailLines
    }

    private func readFollowRequest(_ request: LogFollowRequest) async {
        guard request.canStream else {
            let result: Result<String, any Error>
            do { result = .success(try await loadLogs(id, request.tailLines)) }
            catch { result = .failure(error) }
            if isCurrent(request) { logsState = .idle(LoadSnapshot(result)) }
            return
        }

        var retryDelay = Duration.seconds(2)
        while isCurrent(request) {
            let started = ContinuousClock.now
            var tail = LogTail(limit: request.tailLines)
            var pending: Task<Void, Never>?
            defer { pending?.cancel() }
            if logsError != nil { logsState = .idle(.unloaded) }
            do {
                try await streamLogs(id, request.tailLines) { chunk in
                    guard self.isCurrent(request) else { return }
                    tail.append(chunk)
                    // A trailing update also publishes the last chunk of a quiet stream.
                    guard pending == nil else { return }
                    pending = Task {
                        try? await Task.sleep(for: .milliseconds(100))
                        guard self.isCurrent(request) else { return }
                        self.logsState = .idle(.value(tail.text))
                        pending = nil
                    }
                }
                pending?.cancel()
                if isCurrent(request) { logsState = .idle(.value(tail.text)) }
            } catch {
                pending?.cancel()
                if isCurrent(request) { logsState = .idle(.failure(error.localizedDescription)) }
            }
            guard isCurrent(request) else { return }
            if ContinuousClock.now - started >= .seconds(30) { retryDelay = .seconds(2) }
            try? await Task.sleep(for: retryDelay)
            retryDelay = min(retryDelay * 2, .seconds(30))
        }
    }
}
