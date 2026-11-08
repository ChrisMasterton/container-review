import Combine
import ContainerReviewCore
import Foundation

@MainActor
final class ContainerStore: ObservableObject {
    @Published var mode: ReviewMode = .projects
    @Published private(set) var projectSelection: SelectionState<String> = .none
    @Published var projectQuery = ""
    @Published private var endpointPreferences: ProjectEndpointPreferences
    @Published private(set) var containerState: LoadState<[ContainerSummary]> = .settled(.unloaded)
    @Published private(set) var containerSelection: SelectionState<String> = .none
    @Published private(set) var portState: LoadState<[LsofListener]> = .settled(.unloaded)
    @Published private(set) var portSelection: SelectionState<String> = .none
    @Published private(set) var socketPressureState: LoadState<SocketPressure> = .settled(.unloaded)
    @Published private(set) var uptime = ProcessInfo.processInfo.systemUptime
    @Published private(set) var refreshState: ActiveRefreshState = .idle
    @Published private(set) var stopState: ContainerStopState = .idle
    @Published private(set) var actionAlert: ActionAlertState = .dismissed
    @Published var sortOrder: ContainerSortOrder = .project
    @Published var scope: ContainerScope = .running {
        didSet { reconcileContainerSelection() }
    }
    @Published var query = ""
    @Published var portQuery = ""

    private let defaults: UserDefaults
    private let loadContainers: () async throws -> [ContainerSummary]
    private let loadPortListeners: () async throws -> [LsofListener]
    private let loadSocketPressure: () async throws -> SocketPressure
    private let sendStop: (String) async throws -> Void
    private let verifyStopped: (String) async throws -> ContainerDetail
    private static let preferredProjectEndpointKeysKey = "preferredProjectEndpointKeys"

    init(
        defaults: UserDefaults = .standard,
        loadContainers: @escaping () async throws -> [ContainerSummary] = { try await DockerRunner.listContainers() },
        loadPortListeners: @escaping () async throws -> [LsofListener] = { try await PortRunner.listListeners() },
        loadSocketPressure: @escaping () async throws -> SocketPressure = { try await PortRunner.socketPressure() },
        sendStop: @escaping (String) async throws -> Void = { try await DockerRunner.sendStop(id: $0) },
        verifyStopped: @escaping (String) async throws -> ContainerDetail = { try await DockerRunner.verifyStopped(id: $0) }
    ) {
        self.defaults = defaults
        self.loadContainers = loadContainers
        self.loadPortListeners = loadPortListeners
        self.loadSocketPressure = loadSocketPressure
        self.sendStop = sendStop
        self.verifyStopped = verifyStopped
        endpointPreferences = ProjectEndpointPreferences(savedData: defaults.data(forKey: Self.preferredProjectEndpointKeysKey))
    }

    private var allContainers: [ContainerSummary] { containerState.snapshot.value ?? [] }
    var portListeners: [LsofListener] { portState.snapshot.value ?? [] }
    var socketPressure: SocketPressure? { socketPressureState.snapshot.value }
    var containerError: String? { containerState.snapshot.error }
    var portError: String? { portState.snapshot.error }
    var socketPressureError: String? { socketPressureState.snapshot.error }
    var isRefreshing: Bool { refreshState.isRefreshing }
    var isStopping: Bool { stopState.isStopping }
    var actionError: String? { actionAlert.message }
    var preferredProjectEndpointKeys: [String: String] { endpointPreferences.keys }

    // Writable projections keep SwiftUI's existing optional-ID bindings on one state owner.
    var selectedProjectID: String? {
        get { projectSelection.id }
        set { projectSelection.select(newValue) }
    }

    var selectedContainerID: String? {
        get { containerSelection.id }
        set { containerSelection.select(newValue) }
    }

    var selectedPortID: String? {
        get { portSelection.id }
        set { portSelection.select(newValue) }
    }

    func reportActionError(_ error: any Error) { actionAlert.present(error.localizedDescription) }
    func dismissActionError() { actionAlert.dismiss() }

    var projects: [ComposeProjectSnapshot] {
        ComposeProjectGrouping.group(allContainers.map(\.projectSnapshot))
    }

    var selectedProject: ComposeProjectSnapshot? {
        projects.first { $0.id == selectedProjectID }
    }

    var filteredProjects: [ComposeProjectSnapshot] {
        let trimmedQuery = projectQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return projects }
        return projects.filter { project in
            [project.name, project.workingDirectory ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
                || project.containers.contains { container in
                    [container.displayName, container.containerName, container.status]
                        .contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
                }
        }
    }

    func preferredEndpoint(for project: ComposeProjectSnapshot) -> ComposeProjectEndpoint? {
        endpointResolution(for: project).endpoint
    }

    func endpointResolution(for project: ComposeProjectSnapshot) -> ProjectEndpointResolution {
        endpointPreferences.resolve(project)
    }

    func setPreferredProjectEndpoint(_ endpoint: ComposeProjectEndpoint, for project: ComposeProjectSnapshot) {
        guard endpointPreferences.choose(endpoint, for: project) else { return }
        if let data = endpointPreferences.savedData {
            defaults.set(data, forKey: Self.preferredProjectEndpointKeysKey)
        }
    }

    var containers: [ContainerSummary] {
        sorted(scope == .all ? allContainers : allContainers.filter(\.isRunning))
    }

    var selectedContainer: ContainerSummary? {
        containers.first { $0.id == selectedContainerID }
    }

    var selectedPort: LsofListener? {
        portListeners.first { $0.id == selectedPortID }
    }

    /// The Ports view's measured TIME_WAIT pressure is more specific than the uptime alone.
    var systemWarning: SystemWarning? {
        systemWarningState.warning
    }

    var systemWarningState: SystemWarningState {
        SystemWarningState(mode: mode, uptime: uptime, pressure: socketPressure, now: Date())
    }

    var projectListState: ListPresentationState {
        ListPresentationState(error: containerError, isRefreshing: isRefreshing,
                              isEmpty: projects.isEmpty, hasMatches: !filteredProjects.isEmpty)
    }

    var containerListState: ListPresentationState {
        ListPresentationState(error: containerError, isRefreshing: isRefreshing,
                              isEmpty: containers.isEmpty, hasMatches: !filteredContainers.isEmpty)
    }

    var portListState: ListPresentationState {
        ListPresentationState(error: portError, isRefreshing: isRefreshing,
                              isEmpty: portListeners.isEmpty, hasMatches: !filteredPortListeners.isEmpty)
    }

    var hiddenNonRunningContainerCount: Int {
        allContainers.filter { !$0.isRunning }.count
    }

    var statusText: String {
        switch mode {
        case .projects:
            let composeCount = projects.filter { !$0.isStandalone }.count
            let runningCount = projects.reduce(0) { $0 + $1.runningCount }
            return containerError ?? "\(composeCount) projects · \(allContainers.count) containers · \(runningCount) running"
        case .containers:
            if containerError == nil, !containers.isEmpty, filteredContainers.isEmpty { return "No matches" }
            return containerError ?? ContainerListPresentation.statusText(
                visibleCount: filteredContainers.count,
                isRunningScope: scope == .running,
                hiddenNonRunningCount: hiddenNonRunningContainerCount
            )
        case .ports:
            let count = filteredPortListeners.count
            return portError ?? "\(count) listener\(count == 1 ? "" : "s") shown"
        }
    }

    var filteredContainers: [ContainerSummary] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return containers }
        return containers.filter { container in
            [
                container.displayName,
                container.image,
                container.projectServiceText,
                container.ports,
                container.status
            ].contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
        }
    }

    var filteredPortListeners: [LsofListener] {
        let trimmedQuery = portQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty else { return portListeners }
        return portListeners.filter { listener in
            [
                String(listener.port),
                listener.command,
                listener.pidText,
                listener.user,
                listener.addressText
            ].contains { $0.localizedCaseInsensitiveContains(trimmedQuery) }
        }
    }

    var emptyListTitle: String {
        ContainerListPresentation.emptyTitle(
            hasVisibleContainers: !containers.isEmpty,
            isRunningScope: scope == .running
        )
    }

    var emptyListDescription: String {
        ContainerListPresentation.emptyDescription(
            hasVisibleContainers: !containers.isEmpty,
            isRunningScope: scope == .running,
            hiddenNonRunningCount: hiddenNonRunningContainerCount
        )
    }

    var canShowHiddenContainers: Bool {
        scope == .running && containers.isEmpty && hiddenNonRunningContainerCount > 0
    }

    func refreshActive() async {
        guard !isStopping else { return }
        if let task = refreshState.task { await task.value; return }
        let task = Task {
            refreshState.start(source: RefreshSource(mode: mode))
            defer { refreshState.finish() }
            uptime = ProcessInfo.processInfo.systemUptime
            repeat {
                switch refreshState.source {
                case .ports:
                    await reloadPortListeners()
                    await reloadSocketPressure()
                case .containers:
                    await reloadContainers()
                case nil:
                    return
                }
            } while refreshState.nextPass(activeSource: RefreshSource(mode: mode), stopRequested: isStopping)
        }
        refreshState.schedule(task)
        await task.value
    }

    func stop(_ container: ContainerSummary) async {
        guard stopState.request(containerID: container.id) else { return }
        defer { stopState.finish() }
        // Finish any older snapshot before stopping; refresh the verified result afterward.
        await refreshState.task?.value
        stopState.refreshFinished()
        do {
            try await sendStop(container.id)
            stopState.commandSucceeded()
            _ = try await verifyStopped(container.id)
            stopState.verificationSucceeded()
            if selectedContainerID == container.id { scope = .all }
            await reloadContainers()
        } catch {
            reportActionError(error)
        }
    }

    private func reloadContainers() async {
        guard containerState.begin() else { return }
        do {
            let containers = try await loadContainers()
            containerState.complete(.success(containers))
        } catch {
            containerState.complete(.failure(error))
        }
        reconcileContainerSelection()
        projectSelection.reconcile(with: projects.map(\.id))
    }

    private func reloadPortListeners() async {
        guard portState.begin() else { return }
        do {
            let listeners = try await loadPortListeners().sorted {
                ($0.port, $0.address, $0.command, $0.pid) < ($1.port, $1.address, $1.command, $1.pid)
            }
            portState.complete(.success(listeners))
        } catch {
            portState.complete(.failure(error))
        }
        portSelection.reconcile(with: portListeners.map(\.id))
    }

    private func reloadSocketPressure() async {
        guard socketPressureState.begin() else { return }
        do {
            let pressure = try await loadSocketPressure()
            socketPressureState.complete(.success(pressure))
        } catch {
            socketPressureState.complete(.failure(error))
        }
    }

    private func reconcileContainerSelection() {
        containerSelection.reconcile(with: containers.map(\.id))
    }

    private func sorted(_ values: [ContainerSummary]) -> [ContainerSummary] {
        values.sorted { lhs, rhs in
            switch sortOrder {
            case .name:
                compare(lhs.displayName, rhs.displayName)
            case .project:
                compare(lhs.projectServiceText, rhs.projectServiceText) || (
                    lhs.projectServiceText == rhs.projectServiceText &&
                    compare(lhs.displayName, rhs.displayName)
                )
            case .image:
                compare(lhs.image, rhs.image) || (
                    lhs.image == rhs.image &&
                    compare(lhs.displayName, rhs.displayName)
                )
            }
        }
    }

    private func compare(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }
}

