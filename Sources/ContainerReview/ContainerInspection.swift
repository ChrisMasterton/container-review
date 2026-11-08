import Combine
import ContainerReviewCore
import Foundation

@MainActor
final class ContainerInspection: ObservableObject {
    let id: String
    @Published private(set) var detailState: DetailRefreshState = .idle(.unloaded)
    @Published private(set) var logsState: LogRefreshState = .idle(.unloaded)
    @Published private(set) var followingState: LogFollowingState = .off
    @Published var tailLines: Int
    private let loadLogs: (String, Int) async throws -> String
    private let loadDetails: (String) async throws -> ContainerDetail

    var detail: ContainerDetail? { detailState.snapshot.value }
    var detailError: String? { detailState.snapshot.error }
    var logs: String { logsState.snapshot.value ?? "" }
    var logsError: String? { logsState.snapshot.error }
    var isLoadingDetail: Bool { detailState.isLoading }
    var isLoadingLogs: Bool { logsState.isLoading }
    var followLogs: Bool {
        get { followingState.isEnabled }
        set { followingState.setEnabled(newValue) }
    }

    init(
        id: String,
        tailLines: Int = 200,
        loadLogs: @escaping (String, Int) async throws -> String = { try await DockerRunner.logs(id: $0, tailLines: $1) },
        loadDetails: @escaping (String) async throws -> ContainerDetail = { try await DockerRunner.inspect(id: $0) }
    ) {
        self.id = id
        self.tailLines = tailLines
        self.loadLogs = loadLogs
        self.loadDetails = loadDetails
    }

    var workingDirectory: URL? {
        guard let path = WorkingDirectoryPath.normalized(from: detail?.workingDirectory) else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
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
        guard logsState.request(tail: tailLines) else { return }
        while let requestedTail = logsState.requestedTail {
            let result: Result<String, any Error>
            do { result = .success(try await loadLogs(id, requestedTail)) }
            catch { result = .failure(error) }
            logsState.complete(result, currentTail: tailLines)
        }
    }
}
