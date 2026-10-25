import AppKit
import ContainerReviewCore
import SwiftUI

struct ContainerSummary: Identifiable, Equatable {
    let id: String
    var shortID: String { String(id.prefix(12)) }
    let name: String
    let image: String
    let state: String
    let status: String
    let runningFor: String
    let ports: String
    let labels: [String: String]

    var displayName: String {
        name.isEmpty ? shortID : name
    }

    var composeProject: String? {
        labels["com.docker.compose.project"]
    }

    var composeService: String? {
        labels["com.docker.compose.service"]
    }

    var composeWorkingDirectory: String? { labels["com.docker.compose.project.working_dir"] }

    var projectServiceText: String {
        switch (composeProject, composeService) {
        case let (project?, service?):
            return "\(project) / \(service)"
        case let (project?, nil):
            return project
        case let (nil, service?):
            return service
        default:
            return "Standalone"
        }
    }

    var portSummary: String {
        ports.isEmpty ? "-" : ports
    }

    var createdAgeText: String {
        runningFor.isEmpty ? "-" : "Created \(runningFor)"
    }

    var isRunning: Bool {
        state == "running"
    }
    var projectSnapshot: ProjectContainerSnapshot {
        ProjectContainerSnapshot(
            containerID: id,
            containerName: displayName,
            projectName: composeProject,
            serviceName: composeService,
            workingDirectory: composeWorkingDirectory,
            state: state,
            status: status,
            publishedPorts: DockerPublishedPortParser.parse(ports)
        )
    }
}

struct DockerPSRecord: Decodable {
    let id: String
    let image: String?
    let names: String?
    let ports: String?
    let runningFor: String?
    let status: String?
    let state: String
    let labels: String?

    enum CodingKeys: String, CodingKey {
        case id = "ID"
        case image = "Image"
        case names = "Names"
        case ports = "Ports"
        case runningFor = "RunningFor"
        case status = "Status"
        case state = "State"
        case labels = "Labels"
    }

    var summary: ContainerSummary {
        return ContainerSummary(
            id: id,
            name: names ?? "",
            image: image ?? "",
            state: state,
            status: status ?? "",
            runningFor: runningFor ?? "",
            ports: ports ?? "",
            labels: Self.parseLabels(labels ?? "")
        )
    }

    private static func parseLabels(_ labels: String) -> [String: String] {
        var parsed: [String: String] = [:]
        for label in labels.split(separator: ",", omittingEmptySubsequences: true) {
            let parts = label.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2 else { continue }
            parsed[String(parts[0])] = String(parts[1])
        }
        return parsed
    }
}

struct ContainerDetail: Equatable {
    let fullID: String
    let image: String
    let imageID: String
    let command: String
    let created: String
    let state: String
    let isRunning: Bool
    let startedAt: String?
    let restartPolicy: String
    let labels: [String: String]
    let ports: [PortMapping]
    let mounts: [MountInfo]
    let networks: [NetworkInfo]

    var shortID: String {
        String(fullID.prefix(12))
    }

    var composeProject: String? {
        labels["com.docker.compose.project"]
    }

    var composeService: String? {
        labels["com.docker.compose.service"]
    }

    var workingDirectory: String? {
        labels["com.docker.compose.project.working_dir"]
    }

    var stateLabel: String {
        state.isEmpty ? "not running" : state.capitalized
    }
}

struct PortMapping: Identifiable, Equatable {
    var id: String { "\(containerPort)-\(host)-\(hostPort)" }
    let containerPort: String
    let host: String
    let hostPort: String

    var url: URL? {
        guard containerPort.hasSuffix("/tcp"), let port = Int(hostPort) else { return nil }
        return LocalHTTPURL.make(host: host, port: port)
    }

    var displayHost: String {
        host.isEmpty ? "localhost" : host
    }
}

extension LsofListener {
    var addressText: String {
        "\(address):\(port)"
    }

    var pidText: String {
        "PID \(pid)"
    }

    var url: URL? { LocalHTTPURL.make(host: address, port: port) }
}

struct MountInfo: Identifiable, Equatable {
    var id: String { destination }
    let source: String
    let destination: String
}

struct NetworkInfo: Identifiable, Equatable {
    var id: String { name }
    let name: String
    let ipAddress: String
}

struct DockerInspectRecord: Decodable {
    let id: String
    let created: String
    let path: String?
    let args: [String]?
    let image: String
    let config: Config
    let state: State
    let hostConfig: HostConfig?
    let networkSettings: NetworkSettings?
    let mounts: [Mount]

    enum CodingKeys: String, CodingKey {
        case id = "Id"
        case created = "Created"
        case path = "Path"
        case args = "Args"
        case image = "Image"
        case config = "Config"
        case state = "State"
        case hostConfig = "HostConfig"
        case networkSettings = "NetworkSettings"
        case mounts = "Mounts"
    }

    struct Config: Decodable {
        let image: String?
        let labels: [String: String]?

        enum CodingKeys: String, CodingKey {
            case image = "Image"
            case labels = "Labels"
        }
    }

    struct State: Decodable {
        let status: String?
        let running: Bool
        let startedAt: String?

        enum CodingKeys: String, CodingKey {
            case status = "Status"
            case running = "Running"
            case startedAt = "StartedAt"
        }
    }

    struct HostConfig: Decodable {
        let restartPolicy: RestartPolicy?

        enum CodingKeys: String, CodingKey {
            case restartPolicy = "RestartPolicy"
        }
    }

    struct RestartPolicy: Decodable {
        let name: String?

        enum CodingKeys: String, CodingKey {
            case name = "Name"
        }
    }

    struct NetworkSettings: Decodable {
        let ports: [String: [PortBinding]?]?
        let networks: [String: Network]?

        enum CodingKeys: String, CodingKey {
            case ports = "Ports"
            case networks = "Networks"
        }
    }

    struct PortBinding: Decodable {
        let hostIP: String?
        let hostPort: String?

        enum CodingKeys: String, CodingKey {
            case hostIP = "HostIp"
            case hostPort = "HostPort"
        }
    }

    struct Network: Decodable {
        let ipAddress: String?

        enum CodingKeys: String, CodingKey {
            case ipAddress = "IPAddress"
        }
    }

    struct Mount: Decodable {
        let source: String?
        let destination: String?

        enum CodingKeys: String, CodingKey {
            case source = "Source"
            case destination = "Destination"
        }
    }

    var detail: ContainerDetail {
        let command = ([path].compactMap { $0 } + (args ?? [])).joined(separator: " ")
        return ContainerDetail(
            fullID: id,
            image: config.image ?? "",
            imageID: image,
            command: command,
            created: created,
            state: state.status ?? "",
            isRunning: state.running,
            startedAt: state.startedAt,
            restartPolicy: hostConfig?.restartPolicy?.name ?? "no",
            labels: config.labels ?? [:],
            ports: Self.portMappings(from: networkSettings?.ports ?? [:]),
            mounts: mounts.map {
                MountInfo(
                    source: $0.source ?? "-",
                    destination: $0.destination ?? "-"
                )
            },
            networks: (networkSettings?.networks ?? [:])
                .map { name, network in
                    NetworkInfo(
                        name: name,
                        ipAddress: network.ipAddress ?? "-"
                    )
                }
                .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        )
    }

    private static func portMappings(from ports: [String: [PortBinding]?]) -> [PortMapping] {
        ports.flatMap { containerPort, bindings -> [PortMapping] in
            guard let bindings, !bindings.isEmpty else {
                return [PortMapping(containerPort: containerPort, host: "-", hostPort: "-")]
            }
            return bindings.map {
                PortMapping(
                    containerPort: containerPort,
                    host: $0.hostIP ?? "",
                    hostPort: $0.hostPort ?? "-"
                )
            }
        }
        .sorted { lhs, rhs in
            lhs.containerPort.localizedStandardCompare(rhs.containerPort) == .orderedAscending
        }
    }
}

enum ContainerSortOrder: String, CaseIterable, Identifiable {
    case name
    case project
    case image

    var id: Self { self }

    var label: String {
        switch self {
        case .name: "Name"
        case .project: "Project"
        case .image: "Image"
        }
    }
}

enum ContainerScope: String, CaseIterable, Identifiable {
    case running
    case all

    var id: Self { self }

    var label: String {
        switch self {
        case .running: "Running"
        case .all: "All"
        }
    }
}

enum ReviewMode: String, CaseIterable, Identifiable {
    case projects
    case containers
    case ports

    var id: Self { self }

    var label: String {
        switch self {
        case .projects: "Projects"
        case .containers: "Containers"
        case .ports: "Ports"
        }
    }

    var systemImage: String {
        switch self {
        case .projects: "square.grid.2x2"
        case .containers: "shippingbox"
        case .ports: "network"
        }
    }
}

enum CommandError: LocalizedError {
    case commandFailed(command: String, detail: String)

    var errorDescription: String? {
        switch self {
        case let .commandFailed(command, detail):
            return detail.isEmpty ? "\(command) failed" : detail
        }
    }
}

struct CommandOutput: Sendable {
    let stdout: String
    let stderr: String
    let exitStatus: Int32

    func checked(command: String) throws -> String {
        guard exitStatus == 0 else {
            throw CommandError.commandFailed(
                command: command,
                detail: (stderr.isEmpty ? stdout : stderr).trimmingCharacters(in: .whitespacesAndNewlines)
            )
        }
        return stdout
    }
}

enum ToolRunner {
    static func executable(named name: String) -> String {
        ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/usr/sbin"]
            .map { "\($0)/\(name)" }
            .first { FileManager.default.isExecutableFile(atPath: $0) } ?? name
    }

    static func run(_ executable: String, arguments: [String], mergeOutput: Bool = false) async throws -> CommandOutput {
        try await Task.detached(priority: .userInitiated) {
            let process = Process()
            let isAbsolute = executable.hasPrefix("/")
            process.executableURL = URL(fileURLWithPath: isAbsolute ? executable : "/usr/bin/env")
            process.arguments = isAbsolute ? arguments : [executable] + arguments

            let stdout = Pipe()
            let stderr = mergeOutput ? nil : Pipe()
            process.standardOutput = stdout
            process.standardError = stderr ?? stdout
            try process.run()

            let outputReader = stdout.fileHandleForReading
            let errorReader = stderr?.fileHandleForReading
            async let outputData = Task.detached { outputReader.readDataToEndOfFile() }.value
            async let errorData = Task.detached { errorReader?.readDataToEndOfFile() ?? Data() }.value
            process.waitUntilExit()
            return await CommandOutput(
                stdout: String(decoding: outputData, as: UTF8.self),
                stderr: String(decoding: errorData, as: UTF8.self),
                exitStatus: process.terminationStatus
            )
        }.value
    }
}

enum DockerRunner {
    static var docker: String {
        ToolRunner.executable(named: "docker")
    }

    static func listContainers() async throws -> [ContainerSummary] {
        let output = try await ToolRunner.run(docker, arguments: ["ps", "--all", "--no-trunc", "--format", "{{json .}}"])
        return try parseContainers(output.checked(command: "docker ps"))
    }

    static func parseContainers(_ output: String) throws -> [ContainerSummary] {
        let decoder = JSONDecoder()
        return try output.split(separator: "\n").map {
            let record = try decoder.decode(DockerPSRecord.self, from: Data($0.utf8))
            guard !record.id.isEmpty else {
                throw CommandError.commandFailed(command: "docker ps", detail: "Docker returned a container without an ID.")
            }
            return record.summary
        }
    }

    static func inspect(id: String) async throws -> ContainerDetail {
        let output = try await ToolRunner.run(docker, arguments: ["inspect", id])
        let records = try JSONDecoder().decode([DockerInspectRecord].self, from: Data(try output.checked(command: "docker inspect").utf8))
        guard let detail = records.first?.detail else {
            throw CommandError.commandFailed(command: "docker inspect \(id)", detail: "No inspect record returned.")
        }
        return detail
    }

    static func logs(id: String, tailLines: Int) async throws -> String {
        let output = try await ToolRunner.run(docker, arguments: [
            "logs",
            "--tail",
            String(tailLines),
            "--timestamps",
            id
        ], mergeOutput: true)
        return try output.checked(command: "docker logs")
    }

    static func stop(id: String) async throws -> ContainerDetail {
        let output = try await ToolRunner.run(docker, arguments: ["stop", id])
        _ = try output.checked(command: "docker stop")
        let detail = try await inspect(id: id)
        if detail.isRunning {
            throw CommandError.commandFailed(
                command: "docker stop \(id)",
                detail: "Docker reported success, but \(detail.shortID) is still \(detail.stateLabel)."
            )
        }
        return detail
    }
}

enum PortRunner {
    static var lsof: String {
        ToolRunner.executable(named: "lsof")
    }

    static func listListeners() async throws -> [LsofListener] {
        let output = try await ToolRunner.run(lsof, arguments: ["-nP", "-iTCP", "-sTCP:LISTEN"])
        // lsof uses exit 1 for an empty match, as well as for failures.
        if output.exitStatus == 1, output.stdout.isEmpty, output.stderr.isEmpty { return [] }
        return LsofListenParser.parse(try output.checked(command: "lsof"))
    }

    static func socketPressure() async throws -> SocketPressure {
        let first = try sysctlInt("net.inet.ip.portrange.first")
        let last = try sysctlInt("net.inet.ip.portrange.last")
        guard first <= last else {
            throw CommandError.commandFailed(command: "sysctl", detail: "Invalid ephemeral port range \(first)-\(last)")
        }
        let output = try await ToolRunner.run(ToolRunner.executable(named: "netstat"), arguments: ["-an", "-p", "tcp"])
        return SocketPressure(
            uptime: ProcessInfo.processInfo.systemUptime,
            ephemeralPorts: first...last,
            timeWaitByLocalAddress: NetstatTimeWaitParser.countsByLocalAddress(
                try output.checked(command: "netstat"),
                localPorts: first...last
            )
        )
    }

    private static func sysctlInt(_ name: String) throws -> Int {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else {
            throw CommandError.commandFailed(command: "sysctl", detail: "Couldn't read \(name)")
        }
        return Int(value)
    }
}

@MainActor
final class ContainerInspection: ObservableObject {
    let id: String
    @Published private(set) var detail: ContainerDetail?
    @Published private(set) var detailError: String?
    @Published private(set) var logs = ""
    @Published private(set) var logsError: String?
    @Published private(set) var isLoadingDetail = false
    @Published private(set) var isLoadingLogs = false
    @Published var followLogs = false
    @Published var tailLines = 200
    private let loadLogs: (String, Int) async throws -> String
    private let loadDetails: (String) async throws -> ContainerDetail
    private var detailRefreshRequested = false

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
        detailRefreshRequested = true
        guard !isLoadingDetail else { return }
        isLoadingDetail = true
        defer { isLoadingDetail = false }
        repeat {
            detailRefreshRequested = false
            do {
                let loadedDetail = try await loadDetails(id)
                if !detailRefreshRequested {
                    detail = loadedDetail
                    detailError = nil
                }
            } catch {
                if !detailRefreshRequested {
                    detail = nil
                    detailError = error.localizedDescription
                }
            }
        } while detailRefreshRequested
    }

    func refreshLogs() async {
        guard !isLoadingLogs else { return }
        isLoadingLogs = true
        defer { isLoadingLogs = false }
        var requestedTail: Int
        repeat {
            requestedTail = tailLines
            do {
                let output = try await loadLogs(id, requestedTail)
                if requestedTail == tailLines {
                    logs = output
                    logsError = nil
                }
            } catch {
                if requestedTail == tailLines {
                    logs = ""
                    logsError = error.localizedDescription
                }
            }
            // A new SwiftUI task may already have been coalesced into this request.
        } while requestedTail != tailLines
    }
}

@MainActor
final class ContainerStore: ObservableObject {
    @Published var mode: ReviewMode = .projects
    @Published var selectedProjectID: String?
    @Published var projectQuery = ""
    @Published private(set) var preferredProjectEndpointKeys: [String: String] = [:]
    @Published private var allContainers: [ContainerSummary] = []
    @Published var selectedContainerID: String?
    @Published private(set) var portListeners: [LsofListener] = []
    @Published var selectedPortID: String?
    @Published private(set) var socketPressure: SocketPressure?
    @Published private(set) var uptime = ProcessInfo.processInfo.systemUptime
    @Published private(set) var containerError: String?
    @Published private(set) var portError: String?
    @Published private(set) var socketPressureError: String?
    @Published private(set) var isRefreshing = false
    @Published private(set) var isStopping = false
    @Published var actionError: String?
    @Published var sortOrder: ContainerSortOrder = .project
    @Published var scope: ContainerScope = .running {
        didSet { reconcileContainerSelection() }
    }
    @Published var query = ""
    @Published var portQuery = ""
    private var refreshTask: Task<Void, Never>?

    private let defaults: UserDefaults
    private let loadContainers: () async throws -> [ContainerSummary]
    private let loadPortListeners: () async throws -> [LsofListener]
    private static let preferredProjectEndpointKeysKey = "preferredProjectEndpointKeys"

    init(
        defaults: UserDefaults = .standard,
        loadContainers: @escaping () async throws -> [ContainerSummary] = { try await DockerRunner.listContainers() },
        loadPortListeners: @escaping () async throws -> [LsofListener] = { try await PortRunner.listListeners() }
    ) {
        self.defaults = defaults
        self.loadContainers = loadContainers
        self.loadPortListeners = loadPortListeners
        if let data = defaults.data(forKey: Self.preferredProjectEndpointKeysKey),
           let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            preferredProjectEndpointKeys = saved
        }
    }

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
        let endpoints = project.endpoints.filter { $0.browserURL != nil }
        if let preferredKey = preferredProjectEndpointKeys[project.id] {
            if let endpoint = endpoints.first(where: { $0.preferenceKey == preferredKey }) { return endpoint }
            let legacyMatches = endpoints.filter { $0.legacyPreferenceKey == preferredKey }
            if legacyMatches.count == 1 { return legacyMatches.first }
        }
        return endpoints.count == 1 ? endpoints.first : nil
    }

    func setPreferredProjectEndpoint(_ endpoint: ComposeProjectEndpoint, for project: ComposeProjectSnapshot) {
        guard endpoint.browserURL != nil else { return }
        preferredProjectEndpointKeys[project.id] = endpoint.preferenceKey
        if let data = try? JSONEncoder().encode(preferredProjectEndpointKeys) {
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
        if mode == .ports, let warning = socketPressure?.warning { return warning }
        return UptimeWarning.warning(uptime: uptime, now: Date())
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
        if let refreshTask { await refreshTask.value; return }
        let task = Task {
            isRefreshing = true
            defer {
                isRefreshing = false
                refreshTask = nil
            }
            uptime = ProcessInfo.processInfo.systemUptime
            var refreshedPorts: Bool
            repeat {
                refreshedPorts = mode == .ports
                if refreshedPorts {
                    await reloadPortListeners()
                    await reloadSocketPressure()
                } else {
                    await reloadContainers()
                }
            } while !isStopping && refreshedPorts != (mode == .ports)
        }
        refreshTask = task
        await task.value
    }

    func stop(_ container: ContainerSummary) async {
        guard !isStopping else { return }
        isStopping = true
        defer { isStopping = false }
        // Finish any older snapshot before stopping; refresh the verified result afterward.
        await refreshTask?.value
        do {
            _ = try await DockerRunner.stop(id: container.id)
            if selectedContainerID == container.id { scope = .all }
            await reloadContainers()
        } catch {
            actionError = error.localizedDescription
        }
    }

    private func reloadContainers() async {
        do {
            allContainers = try await loadContainers()
            containerError = nil
        } catch {
            allContainers = []
            containerError = error.localizedDescription
        }
        reconcileContainerSelection()
        if !projects.contains(where: { $0.id == selectedProjectID }) { selectedProjectID = nil }
    }

    private func reloadPortListeners() async {
        do {
            portListeners = try await loadPortListeners().sorted {
                ($0.port, $0.address, $0.command, $0.pid) < ($1.port, $1.address, $1.command, $1.pid)
            }
            portError = nil
            if !portListeners.contains(where: { $0.id == selectedPortID }) { selectedPortID = nil }
        } catch {
            portListeners = []
            selectedPortID = nil
            portError = error.localizedDescription
        }
    }

    private func reloadSocketPressure() async {
        do {
            socketPressure = try await PortRunner.socketPressure()
            socketPressureError = nil
        } catch {
            socketPressure = nil
            socketPressureError = error.localizedDescription
        }
    }

    private func reconcileContainerSelection() {
        if !containers.contains(where: { $0.id == selectedContainerID }) { selectedContainerID = nil }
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

struct ContentView: View {
    @EnvironmentObject private var store: ContainerStore

    private var activeSearchText: Binding<String> {
        Binding(
            get: {
                switch store.mode {
                case .projects: store.projectQuery
                case .containers: store.query
                case .ports: store.portQuery
                }
            },
            set: {
                switch store.mode {
                case .projects:
                    store.projectQuery = $0
                case .containers:
                    store.query = $0
                case .ports:
                    store.portQuery = $0
                }
            }
        )
    }

    private var searchPrompt: String {
        switch store.mode {
        case .projects: "Filter projects"
        case .containers: "Filter containers"
        case .ports: "Filter ports"
        }
    }

    private var actionErrorPresented: Binding<Bool> {
        Binding(
            get: { store.actionError != nil },
            set: { if !$0 { store.actionError = nil } }
        )
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                if let warning = store.systemWarning {
                    SystemWarningBanner(warning: warning)
                }

                switch store.mode {
                case .projects:
                    ProjectSidebar()
                case .containers:
                    ContainerSidebar()
                case .ports:
                    PortSidebar()
                }

                Divider()
                StatusBar()
            }
            .frame(idealWidth: 300)
            .navigationSplitViewColumnWidth(min: 280, ideal: 300, max: 420)
        } detail: {
            switch store.mode {
            case .projects:
                ProjectDetailView()
            case .containers:
                DetailView()
            case .ports:
                PortDetailView()
            }
        }
        .frame(minWidth: 1000, minHeight: 620)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Picker("View", selection: $store.mode) {
                    ForEach(ReviewMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 285)
            }

            ToolbarItemGroup {
                Button {
                    Task { await store.refreshActive() }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .help("Refresh the current view (⌘R)")
            }
        }
        .searchable(
            text: activeSearchText,
            placement: .sidebar,
            prompt: Text(searchPrompt)
        )
        .alert("Action Failed", isPresented: actionErrorPresented) {
            Button("OK", role: .cancel) {
                store.actionError = nil
            }
        } message: {
            Text(store.actionError ?? "")
        }
        .task(id: store.mode) {
            while !Task.isCancelled {
                await store.refreshActive()
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
            }
        }
    }
}

struct ProjectSidebar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        ListHeader(title: "Projects", symbol: "square.grid.2x2")

        List(selection: $store.selectedProjectID) {
            ForEach(store.filteredProjects) { project in
                ProjectRow(project: project)
                    .tag(project.id)

            }
        }
        .listStyle(.sidebar)
        .overlay {
            if let error = store.containerError {
                ContentUnavailableView("Docker Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if store.isRefreshing && store.projects.isEmpty {
                ProgressView("Loading projects…")
            } else if store.filteredProjects.isEmpty {
                ContentUnavailableView(
                    store.projects.isEmpty ? "No Docker Projects" : "No Matches",
                    systemImage: "square.grid.2x2",
                    description: Text(store.projects.isEmpty
                        ? "Docker did not report any Compose projects or standalone containers."
                        : "Try a different filter.")
                )
            }
        }
    }
}

struct ProjectRow: View {
    let project: ComposeProjectSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StatusDot(state: project.aggregateState, status: project.aggregateStatus, size: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(project.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    if project.isStandalone {
                        Text("Unlabeled")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(project.serviceSummary)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(project.runningSummary, systemImage: "shippingbox")
                    Label("\(project.endpoints.count) endpoint\(project.endpoints.count == 1 ? "" : "s")", systemImage: "network")
                }
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }
}

struct ProjectDetailView: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        Group {
            if let project = store.selectedProject {
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 16) {
                            ProjectDetailHeader(project: project)
                            ProjectOverview(project: project)
                        }

                        Divider()

                        VStack(alignment: .leading, spacing: 10) {
                            ProjectSectionHeading(title: "Services", count: project.containerCount)
                            ForEach(project.containers, id: \.containerID) { container in
                                ProjectServiceCard(project: project, container: container)
                            }
                        }

                        ProjectEndpointsSection(project: project)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView(
                    "Select a Project",
                    systemImage: "square.grid.2x2",
                    description: Text("Choose a Compose project to review its services, endpoints, workspace, and recent logs.")
                )
            }
        }
    }
}

struct ProjectDetailHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot
    @State private var isOpeningShell = false

    private var workingDirectory: URL? {
        guard let path = WorkingDirectoryPath.normalized(from: project.workingDirectory) else { return nil }
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDirectory), isDirectory.boolValue else { return nil }
        return URL(fileURLWithPath: path, isDirectory: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Text(project.name)
                        .font(.title.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(project.name)
                    Spacer(minLength: 12)
                    Label {
                        Text(project.aggregateStatus)
                            .font(.callout.weight(.medium))
                    } icon: {
                        StatusDot(state: project.aggregateState, status: project.aggregateStatus, size: 8)
                            .accessibilityHidden(true)
                    }
                    .fixedSize()
                }

                if let directory = project.workingDirectory {
                    Label(directory, systemImage: "folder")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .help(directory)
                }
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }
                VStack(alignment: .leading, spacing: 10) { actions }
            }
            .controlSize(.regular)
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button {
            if let url = store.preferredEndpoint(for: project)?.browserURL { NSWorkspace.shared.open(url) }
        } label: {
            Label("Open App", systemImage: "arrow.up.forward.square")
        }
        .buttonStyle(.borderedProminent)
        .tint(store.preferredEndpoint(for: project) == nil ? Color.secondary : Color.accentColor)
        .disabled(store.preferredEndpoint(for: project) == nil)
        .help(openAppHelp)

        ProjectEndpointPicker(project: project)

        Button {
            guard let directory = workingDirectory else { return }
            isOpeningShell = true
            Task {
                defer { isOpeningShell = false }
                do {
                    let output = try await ToolRunner.run("/usr/bin/osascript", arguments: GhosttyLaunchCommand.arguments(workingDirectory: directory.path))
                    _ = try output.checked(command: "Open Ghostty")
                } catch { store.actionError = error.localizedDescription }
            }
        } label: {
            Label("Open Shell", systemImage: "terminal")
        }
        .disabled(workingDirectory == nil || isOpeningShell)
        .help(workingDirectory?.path ?? "No available host working directory")
    }

    private var openAppHelp: String {
        if let endpoint = store.preferredEndpoint(for: project) {
            return "Open \(endpoint.browserURL?.absoluteString ?? endpoint.mappingText)."
        }
        return !project.endpoints.contains { $0.browserURL != nil }
            ? "This project does not publish a TCP endpoint to open as HTTP."
            : "Choose the project's app endpoint first."
    }
}

struct ProjectEndpointPicker: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot

    private var appEndpoints: [ComposeProjectEndpoint] {
        project.endpoints.filter { $0.browserURL != nil }
    }

    var body: some View {
        Menu {
            if appEndpoints.isEmpty {
                Text("No published TCP endpoints")
            } else {
                ForEach(appEndpoints) { endpoint in
                    Button {
                        store.setPreferredProjectEndpoint(endpoint, for: project)
                    } label: {
                        Label(
                            "\(endpoint.serviceName) · \(endpoint.mappingText)",
                            systemImage: store.preferredEndpoint(for: project)?.id == endpoint.id ? "checkmark" : "network"
                        )
                    }
                }
            }
        } label: {
            Label(endpointLabel, systemImage: "network")
        }
        .disabled(appEndpoints.isEmpty)
    }

    private var endpointLabel: String {
        guard let endpoint = store.preferredEndpoint(for: project) else { return "Choose App Endpoint" }
        return "App :\(endpoint.hostPort)"
    }
}

struct ProjectOverview: View {
    let project: ComposeProjectSnapshot

    var body: some View {
        HStack(spacing: 16) {
            Label("\(project.runningCount) of \(project.containerCount) running", systemImage: "shippingbox")

            if project.healthyCount > 0 {
                Label("\(project.healthyCount) healthy", systemImage: "checkmark.circle")
            }

            if project.unhealthyCount > 0 {
                Label("\(project.unhealthyCount) unhealthy", systemImage: "exclamationmark.circle")
                    .foregroundStyle(.red)
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}

struct ProjectSectionHeading: View {
    let title: String
    let count: Int

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.headline)
            Text(String(count))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ProjectEndpointsSection: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProjectSectionHeading(title: "Endpoints", count: project.endpoints.count)

            if project.endpoints.isEmpty {
                EmptySectionText("No host ports are published by this project.")
            } else {
                VStack(spacing: 0) {
                    ForEach(project.endpoints) { endpoint in
                        if endpoint.id != project.endpoints.first?.id {
                            Divider()
                                .padding(.horizontal, 12)
                        }
                        ProjectEndpointRow(
                            project: project,
                            endpoint: endpoint,
                            isPrimary: store.preferredEndpoint(for: project)?.id == endpoint.id
                        )
                    }
                }
                .background(.quaternary.opacity(0.3))
                .clipShape(RoundedRectangle(cornerRadius: 9))
            }
        }
    }
}

struct ProjectEndpointRow: View {
    @EnvironmentObject private var store: ContainerStore
    let project: ComposeProjectSnapshot
    let endpoint: ComposeProjectEndpoint
    let isPrimary: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "network")
                .foregroundStyle(.secondary)
                .frame(width: 18)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(endpoint.serviceName)
                    .font(.callout.weight(.medium))
                Text(endpoint.mappingText)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .lineLimit(1)
            .truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .help("\(endpoint.serviceName) · \(endpoint.mappingText)")

            if isPrimary {
                Label("Primary", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
                    .fixedSize()
            } else {
                Button("Use for App") {
                    store.setPreferredProjectEndpoint(endpoint, for: project)
                }
                .disabled(endpoint.browserURL == nil)
                .fixedSize()
            }

            Button("Open as HTTP") {
                if let url = endpoint.browserURL { NSWorkspace.shared.open(url) }
            }
            .disabled(endpoint.browserURL == nil)
            .fixedSize()
        }
        .padding(12)
    }
}

struct ProjectServiceCard: View {
    let project: ComposeProjectSnapshot
    let container: ProjectContainerSnapshot
    @State private var logsExpanded = false
    @StateObject private var inspection: ContainerInspection

    init(project: ComposeProjectSnapshot, container: ProjectContainerSnapshot) {
        self.project = project
        self.container = container
        _inspection = StateObject(wrappedValue: ContainerInspection(id: container.containerID, tailLines: 100))
    }

    private var endpoints: [ComposeProjectEndpoint] {
        project.endpoints.filter { $0.containerID == container.containerID }
    }

    var body: some View {
        DisclosureGroup(isExpanded: $logsExpanded) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Last 100 log lines")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Refresh") {
                        Task { await inspection.refreshLogs() }
                    }
                    .disabled(inspection.isLoadingLogs)
                }

                if inspection.isLoadingLogs && inspection.logs.isEmpty {
                    ProgressView("Loading logs...")
                        .frame(maxWidth: .infinity, minHeight: 90)
                } else {
                    ScrollView([.vertical, .horizontal]) {
                        Text(inspection.logsError ?? (inspection.logs.isEmpty ? "No log output returned." : inspection.logs))
                            .foregroundStyle(Color(nsColor: NSColor(calibratedWhite: 0.84, alpha: 1)))
                            .font(.system(size: 11, design: .monospaced))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(minHeight: 100, maxHeight: 220)
                    .background(Color(nsColor: NSColor(calibratedWhite: 0.055, alpha: 1)))
                    .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
            .padding(.top, 10)
        } label: {
            HStack(spacing: 10) {
                StatusDot(state: container.state, status: container.status, size: 9)
                VStack(alignment: .leading, spacing: 4) {
                    Text(container.displayName)
                        .font(.body.weight(.semibold))
                    if container.containerName != container.displayName {
                        Text(container.containerName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(container.containerName)

                if !endpoints.isEmpty {
                    Text(endpoints.map { ":\($0.hostPort)" }.joined(separator: ", "))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                StatusPill(
                    text: container.status.isEmpty ? container.state.capitalized : container.status
                )
                .lineLimit(1)
                .help(container.status.isEmpty ? container.state.capitalized : container.status)
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.35))
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .task(id: logsExpanded) {
            if logsExpanded { await inspection.refreshLogs() }
        }
    }
}

struct ContainerSidebar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        ListHeader(title: "Containers", symbol: "shippingbox")

        HStack(spacing: 10) {
            Picker("Scope", selection: $store.scope) {
                ForEach(ContainerScope.allCases) { scope in
                    Text(scope.label).tag(scope)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Picker("Sort", selection: $store.sortOrder) {
                ForEach(ContainerSortOrder.allCases) { order in
                    Text(order.label).tag(order)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .fixedSize()
            .help("Sort containers by \(store.sortOrder.label.lowercased())")
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .background(.bar)

        List(selection: $store.selectedContainerID) {
            ForEach(store.filteredContainers) { container in
                ContainerRow(container: container)
                    .tag(container.id)
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if let error = store.containerError {
                ContentUnavailableView("Docker Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if store.isRefreshing && store.containers.isEmpty {
                ProgressView("Loading containers…")
            } else if store.filteredContainers.isEmpty {
                ContentUnavailableView {
                    Label(store.emptyListTitle, systemImage: "shippingbox")
                } description: {
                    Text(store.emptyListDescription)
                } actions: {
                    if store.canShowHiddenContainers {
                        Button("Show All Containers") {
                            store.scope = .all
                        }
                    }
                }
            }
        }
    }
}

struct PortSidebar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        ListHeader(title: "Listening Ports", symbol: "network")

        if let error = store.socketPressureError {
            Label("Couldn't check TIME_WAIT sockets: \(error)", systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
        }

        List(selection: $store.selectedPortID) {
            ForEach(store.filteredPortListeners) { listener in
                PortRow(listener: listener)
                    .tag(listener.id)
            }
        }
        .listStyle(.sidebar)
        .overlay {
            if let error = store.portError {
                ContentUnavailableView("Ports Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if store.isRefreshing && store.portListeners.isEmpty {
                ProgressView("Loading listeners…")
            } else if store.filteredPortListeners.isEmpty {
                ContentUnavailableView(
                    store.portListeners.isEmpty ? "No Listening Ports" : "No Matches",
                    systemImage: "network",
                    description: Text(store.portListeners.isEmpty ? "No TCP listeners were reported by the OS." : "Try a different filter.")
                )
            }
        }
    }
}

struct SystemWarningBanner: View {
    let warning: SystemWarning

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(warning.title, systemImage: "exclamationmark.triangle.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(.orange)
            Text(warning.message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.orange.opacity(0.12), ignoresSafeAreaEdges: [])
    }
}

struct ListHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let title: String
    let symbol: String

    var body: some View {
        HStack(spacing: 10) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Spacer()
            if store.isRefreshing { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

struct ContainerRow: View {
    let container: ContainerSummary

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            StatusDot(state: container.state, status: container.status, size: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(container.displayName)
                        .font(.body.weight(.semibold))
                        .lineLimit(1)
                    Text(container.projectServiceText)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Text(container.image)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(container.createdAgeText, systemImage: "calendar")
                    Label(container.portSummary, systemImage: "network")
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }
}

struct PortRow: View {
    let listener: LsofListener

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(Color.blue)
                .frame(width: 9, height: 9)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 5) {
                Text(String(listener.port))
                    .font(.body.weight(.semibold))
                    .lineLimit(1)

                Text("\(listener.command) \(listener.pidText)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                HStack(spacing: 10) {
                    Label(listener.addressText, systemImage: "network")
                    Label(listener.family, systemImage: "point.3.connected.trianglepath.dotted")
                }
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 5)
    }
}

struct DetailView: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        if let container = store.selectedContainer {
            ContainerInspectionView(container: container)
                .id(container.id)
        } else {
            ContentUnavailableView(
                "Select a Container", systemImage: "shippingbox",
                description: Text("Choose a Docker container to inspect metadata and logs.")
            )
        }
    }
}

struct ContainerInspectionView: View {
    let container: ContainerSummary
    @StateObject private var inspection: ContainerInspection

    init(container: ContainerSummary) {
        self.container = container
        _inspection = StateObject(wrappedValue: ContainerInspection(id: container.id))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                DetailHeader(container: container, inspection: inspection)
                if inspection.isLoadingDetail && inspection.detail == nil {
                    ProgressView("Loading container details…")
                        .frame(maxWidth: .infinity, minHeight: 160)
                } else if let detail = inspection.detail {
                    MetadataGrid(detail: detail)
                    ResourceSections(detail: detail)
                } else if let error = inspection.detailError {
                    ContentUnavailableView("Details Unavailable", systemImage: "exclamationmark.triangle", description: Text(error))
                }
                LogsSection(inspection: inspection)
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task(id: container.state) {
            await inspection.refreshDetails()
        }
    }
}

struct PortDetailView: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        Group {
            if let listener = store.selectedPort {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        PortDetailHeader(listener: listener)
                        PortMetadataGrid(listener: listener)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                ContentUnavailableView(
                    "Select a Port",
                    systemImage: "network",
                    description: Text("Choose a listening TCP port to inspect the owning process.")
                )
            }
        }
    }
}

struct PortDetailHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let listener: LsofListener

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "network")
                    .font(.title3)
                    .foregroundStyle(.blue)
                Text("Port \(String(listener.port))")
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)

                StatusPill(text: listener.family)

                Spacer()
            }

            HStack(spacing: 10) {
                Button { copyText(String(listener.port)) } label: {
                    Label("Copy Port", systemImage: "doc.on.doc")
                }

                if let url = listener.url {
                    Link("Open as HTTP", destination: url)
                }
            }
            .controlSize(.regular)
        }
    }
}

struct PortMetadataGrid: View {
    let listener: LsofListener

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 34, verticalSpacing: 8) {
            GridRow {
                MetadataColumn(items: [
                    ("Command", listener.command),
                    ("PID", String(listener.pid)),
                    ("User", listener.user),
                    ("File Descriptor", listener.fileDescriptor),
                    ("Endpoint", listener.endpoint)
                ])
                MetadataColumn(items: [
                    ("Address", listener.address),
                    ("Port", String(listener.port)),
                    ("Family", listener.family)
                ])
            }
        }
        .padding(.vertical, 4)
    }
}

struct DetailHeader: View {
    @EnvironmentObject private var store: ContainerStore
    let container: ContainerSummary
    @ObservedObject var inspection: ContainerInspection
    @State private var isOpeningShell = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                StatusDot(state: container.state, status: container.status, size: 12)
                Text(container.displayName)
                    .font(.title2.weight(.semibold))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
            }
            StatusPill(text: container.status)

            HStack(spacing: 10) {
                Button("Copy ID") { copyText(container.id) }
                Menu("Open as HTTP") {
                    ForEach(inspection.detail?.ports.filter { $0.url != nil } ?? []) { port in
                        if let url = port.url { Link(url.absoluteString, destination: url) }
                    }
                }
                .disabled(inspection.detail?.ports.contains { $0.url != nil } != true)
                Button("Open Shell") {
                    guard let directory = inspection.workingDirectory else { return }
                    isOpeningShell = true
                    Task {
                        defer { isOpeningShell = false }
                        do {
                            let output = try await ToolRunner.run("/usr/bin/osascript", arguments: GhosttyLaunchCommand.arguments(workingDirectory: directory.path))
                            _ = try output.checked(command: "Open Ghostty")
                        } catch { store.actionError = error.localizedDescription }
                    }
                }
                .disabled(inspection.workingDirectory == nil || isOpeningShell)
                .help(inspection.workingDirectory?.path ?? "No available host working directory")
            }
            HStack(spacing: 10) {
                Button("Refresh Details") { Task { await inspection.refreshDetails() } }
                    .disabled(inspection.isLoadingDetail)
                Button("Stop Container", role: .destructive) { Task { await store.stop(container) } }
                    .disabled(store.isStopping || !container.isRunning)
            }
        }
    }
}

struct MetadataGrid: View {
    let detail: ContainerDetail

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 34, verticalSpacing: 8) {
            GridRow {
                MetadataColumn(items: [
                    ("Image", detail.image),
                    ("Image ID", String(detail.imageID.prefix(24))),
                    ("Container ID", detail.shortID),
                    ("Command", detail.command),
                    ("Created", formatDockerDate(detail.created))
                ])
                MetadataColumn(items: [
                    ("Compose Project", detail.composeProject ?? "-"),
                    ("Compose Service", detail.composeService ?? "-"),
                    ("Working Directory", detail.workingDirectory ?? "-"),
                    ("Restart Policy", detail.restartPolicy),
                    ("Started", formatDockerDate(detail.startedAt ?? "-"))
                ])
            }
        }
        .padding(.vertical, 4)
    }
}

struct MetadataColumn: View {
    let items: [(String, String)]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
            ForEach(items, id: \.0) { label, value in
                GridRow {
                    Text(label)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(value.isEmpty ? "-" : value)
                        .font(.callout)
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }
}

struct ResourceSections: View {
    let detail: ContainerDetail

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 22, verticalSpacing: 12) {
            GridRow {
                DetailSection(title: "Ports") {
                    if detail.ports.isEmpty {
                        EmptySectionText("No published ports")
                    } else {
                        ForEach(detail.ports) { port in
                            ResourceLine(
                                leading: port.containerPort,
                                trailing: "\(port.displayHost):\(port.hostPort)",
                                symbol: port.url == nil ? "circle" : "circle.fill",
                                color: port.url == nil ? .secondary : .green
                            )
                        }
                    }
                }

                DetailSection(title: "Mounts") {
                    if detail.mounts.isEmpty {
                        EmptySectionText("No mounts")
                    } else {
                        ForEach(detail.mounts) { mount in
                            ResourceLine(
                                leading: mount.destination,
                                trailing: mount.source,
                                symbol: "externaldrive",
                                color: .blue
                            )
                        }
                    }
                }

                DetailSection(title: "Networks") {
                    if detail.networks.isEmpty {
                        EmptySectionText("No networks")
                    } else {
                        ForEach(detail.networks) { network in
                            ResourceLine(
                                leading: network.name,
                                trailing: network.ipAddress,
                                symbol: "point.3.connected.trianglepath.dotted",
                                color: .purple
                            )
                        }
                    }
                }
            }
        }
    }
}

struct DetailSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.headline)
            VStack(alignment: .leading, spacing: 7) {
                content
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct ResourceLine: View {
    let leading: String
    let trailing: String
    let symbol: String
    let color: Color

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.caption2)
                .foregroundStyle(color)
                .frame(width: 14)
            Text(leading)
                .font(.callout.weight(.medium))
                .lineLimit(1)
            Text(trailing)
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }
}

struct EmptySectionText: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.tertiary)
    }
}

struct LogsSection: View {
    @ObservedObject var inspection: ContainerInspection

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Logs")
                        .font(.headline)
                    Text(inspection.followLogs ? "Refreshing every 2 seconds" : "Follow is off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Toggle("Follow", isOn: $inspection.followLogs)
                    .toggleStyle(.switch)
                    .frame(width: 92, alignment: .trailing)
                Stepper("Tail \(inspection.tailLines)", value: $inspection.tailLines, in: 50...2000, step: 50)
                    .frame(width: 112)
                Button { Task { await inspection.refreshLogs() } } label: {
                    Label("Refresh Logs", systemImage: "arrow.clockwise")
                }
                .disabled(inspection.isLoadingLogs)
            }

            ScrollView([.vertical, .horizontal]) {
                Text(inspection.logsError ?? (inspection.logs.isEmpty ? "No log output returned for the selected tail." : inspection.logs))
                    .foregroundStyle(Color(nsColor: NSColor(calibratedWhite: 0.84, alpha: 1)))
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(minHeight: 260)
            .background(Color(nsColor: NSColor(calibratedWhite: 0.055, alpha: 1)))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 1)
            }

            HStack {
                Text("Bounded log tail")
                Spacer()
                if inspection.isLoadingLogs {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .task(id: inspection.followLogs) {
            guard inspection.followLogs else { return }
            while !Task.isCancelled {
                await inspection.refreshLogs()
                do { try await Task.sleep(for: .seconds(2)) } catch { return }
            }
        }
        .task(id: inspection.tailLines) { await inspection.refreshLogs() }
    }
}

extension ComposeProjectSnapshot {
    var aggregateState: String {
        if runningCount == containerCount, containerCount > 0 { return "running" }
        if runningCount == 0 { return "exited" }
        return "partial"
    }

    var aggregateStatus: String {
        if unhealthyCount > 0 { return "Unhealthy" }
        if runningCount == 0 { return "Stopped" }
        if runningCount < containerCount { return "Needs Attention" }
        if healthyCount > 0 { return "Healthy" }
        return "Running"
    }

    var runningSummary: String {
        "\(runningCount)/\(containerCount) running"
    }

    var serviceSummary: String {
        let names = containers.map(\.displayName)
        guard names.count > 3 else { return names.joined(separator: " · ") }
        return names.prefix(3).joined(separator: " · ") + " +\(names.count - 3)"
    }
}

struct StatusPill: View {
    let text: String

    var body: some View {
        Text(text.isEmpty ? "-" : text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.secondary.opacity(0.16))
            .foregroundStyle(.secondary)
            .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

struct StatusDot: View {
    let state: String
    let status: String
    let size: CGFloat

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: size, height: size)
            .overlay {
                Circle()
                    .stroke(.white.opacity(0.35), lineWidth: 1)
            }
            .shadow(color: color.opacity(0.45), radius: size * 0.45)
            .accessibilityLabel(accessibilityText)
    }

    private var color: Color {
        if status.localizedCaseInsensitiveContains("unhealthy") {
            return .red
        }
        if status.localizedCaseInsensitiveContains("healthy") {
            return .green
        }
        if state == "running" {
            return .green
        }
        if state.localizedCaseInsensitiveContains("exited") {
            return .secondary
        }
        return .orange
    }

    private var accessibilityText: String {
        status.isEmpty ? state : status
    }
}

struct StatusBar: View {
    @EnvironmentObject private var store: ContainerStore

    var body: some View {
        HStack(spacing: 8) {
            Text(store.statusText)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .help(store.statusText)
            Spacer()
            if store.mode == .containers {
                Text(store.scope == .running ? "Running only" : "All containers")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct MenuBarContent: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("Open Container Review") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Divider()
        Button("Quit") { NSApp.terminate(nil) }
    }
}

@main
struct ContainerReviewApp: App {
    @StateObject private var store = ContainerStore()

    var body: some Scene {
        Window("Container Review", id: "main") {
            ContentView().environmentObject(store)
        }
        .commands {
            CommandGroup(after: .newItem) {
                Button("Refresh") { Task { await store.refreshActive() } }
                    .keyboardShortcut("r", modifiers: [.command])
            }
        }
        MenuBarExtra("Container Review", systemImage: "shippingbox") {
            MenuBarContent()
        }
    }
}

private func copyText(_ value: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(value, forType: .string)
}

private func formatDockerDate(_ value: String) -> String {
    guard !value.isEmpty, value != "-" else { return "-" }
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: value) {
        return date.formatted(date: .abbreviated, time: .shortened)
    }
    formatter.formatOptions = [.withInternetDateTime]
    if let date = formatter.date(from: value) {
        return date.formatted(date: .abbreviated, time: .shortened)
    }
    return value
}
