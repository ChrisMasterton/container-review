import Foundation

public struct ProjectContainerSnapshot: Equatable, Sendable {
    public let containerID: String
    public let containerName: String
    public let projectName: String?
    public let serviceName: String?
    public let workingDirectory: String?
    public let state: String
    public let status: String
    public let publishedPorts: [DockerPublishedPort]

    public init(
        containerID: String,
        containerName: String,
        projectName: String?,
        serviceName: String?,
        workingDirectory: String?,
        state: String,
        status: String,
        publishedPorts: [DockerPublishedPort]
    ) {
        self.containerID = containerID
        self.containerName = containerName
        self.projectName = projectName
        self.serviceName = serviceName
        self.workingDirectory = workingDirectory
        self.state = state
        self.status = status
        self.publishedPorts = publishedPorts
    }

    public var displayName: String {
        let service = serviceName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return service.isEmpty ? containerName : service
    }

    public var isRunning: Bool {
        ContainerRuntime(state).isRunning
    }

    public var isHealthy: Bool {
        healthState == .healthy
    }

    public var isUnhealthy: Bool {
        healthState == .unhealthy
    }

    public var healthState: ContainerHealthState { ContainerHealthState(status: status) }
}

public struct ComposeProjectEndpoint: Identifiable, Equatable, Sendable {
    public let containerID: String
    public let serviceName: String
    public let hostAddress: String
    public let hostPort: Int
    public let containerPort: Int?
    public let transportProtocol: String?

    public var id: String {
        "\(containerID):\(displayHost):\(hostPort)/\(transportProtocol ?? "")"
    }

    public var preferenceKey: String {
        preferenceKey(host: displayHost)
    }

    public var exactPreferenceKey: String {
        "v2|\(hostPort)|\(preferenceKey)"
    }

    public static func stablePreferenceKey(from key: String) -> String {
        let components = key.split(separator: "|", maxSplits: 2)
        guard components.count == 3, components[0] == "v2",
              let port = Int(components[1]), (1...65535).contains(port),
              components[2].filter({ $0 == "|" }).count == 3 else { return key }
        return String(components[2])
    }

    // Earlier versions collapsed explicit loopback addresses into localhost when saving a choice.
    public var legacyPreferenceKey: String {
        preferenceKey(host: ["127.0.0.1", "::1"].contains(hostAddress) ? "localhost" : displayHost)
    }

    private func preferenceKey(host: String) -> String {
        let stablePort = containerPort ?? hostPort
        return "\(serviceName.lowercased())|\(host)|\(stablePort)|\(transportProtocol ?? "")"
    }

    public var displayHost: String {
        switch hostAddress {
        case "", "*", "0.0.0.0", "::": "localhost"
        default: hostAddress
        }
    }

    public var browserURL: URL? {
        guard transportProtocol == "tcp" else { return nil }
        return LocalHTTPURL.make(host: displayHost, port: hostPort)
    }

    public var mappingText: String {
        guard let containerPort else { return "\(displayHost):\(hostPort)" }
        let suffix = transportProtocol.map { "/\($0)" } ?? ""
        return "\(displayHost):\(hostPort) → \(containerPort)\(suffix)"
    }
}

public struct ComposeProjectSnapshot: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let workingDirectory: String?
    public let containers: [ProjectContainerSnapshot]
    public let isStandalone: Bool

    public var containerCount: Int { containers.count }
    public var runningCount: Int { containers.filter(\.isRunning).count }
    public var healthyCount: Int { containers.filter(\.isHealthy).count }
    public var unhealthyCount: Int { containers.filter(\.isUnhealthy).count }

    public let endpoints: [ComposeProjectEndpoint]
    public let endpointsByContainer: [String: [ComposeProjectEndpoint]]

    init(id: String, name: String, workingDirectory: String?, containers: [ProjectContainerSnapshot], isStandalone: Bool) {
        self.id = id
        self.name = name
        self.workingDirectory = workingDirectory
        self.containers = containers
        self.isStandalone = isStandalone
        endpoints = Self.makeEndpoints(containers)
        endpointsByContainer = Dictionary(grouping: endpoints, by: \.containerID)
    }

    private static func makeEndpoints(_ containers: [ProjectContainerSnapshot]) -> [ComposeProjectEndpoint] {
        var seenBindings: Set<String> = []
        return containers.flatMap { container in
            container.publishedPorts.compactMap { port in
                let endpoint = ComposeProjectEndpoint(
                    containerID: container.containerID,
                    serviceName: container.displayName,
                    hostAddress: port.hostAddress,
                    hostPort: port.hostPort,
                    containerPort: port.containerPort,
                    transportProtocol: port.transportProtocol
                )
                let bindingKey = "\(endpoint.displayHost):\(endpoint.hostPort)/\(endpoint.transportProtocol ?? "")"
                guard seenBindings.insert(bindingKey).inserted else { return nil }
                return endpoint
            }
        }
        .sorted {
            if $0.hostPort != $1.hostPort { return $0.hostPort < $1.hostPort }
            let hostComparison = $0.displayHost.localizedStandardCompare($1.displayHost)
            if hostComparison != .orderedSame { return hostComparison == .orderedAscending }
            return ($0.transportProtocol ?? "") < ($1.transportProtocol ?? "")
        }
    }
}

public enum ComposeProjectGrouping {
    public static func group(_ containers: [ProjectContainerSnapshot]) -> [ComposeProjectSnapshot] {
        let normalized = containers.map { container in
            ProjectContainerSnapshot(
                containerID: container.containerID,
                containerName: container.containerName,
                projectName: trimmed(container.projectName),
                serviceName: trimmed(container.serviceName),
                workingDirectory: WorkingDirectoryPath.normalized(from: container.workingDirectory),
                state: container.state,
                status: container.status,
                publishedPorts: container.publishedPorts
            )
        }

        let grouped = Dictionary(grouping: normalized, by: groupKey)
        return grouped.map { key, members in
            let sortedMembers = members.sorted {
                let displayComparison = $0.displayName.localizedStandardCompare($1.displayName)
                if displayComparison != .orderedSame { return displayComparison == .orderedAscending }
                return $0.containerName.localizedStandardCompare($1.containerName) == .orderedAscending
            }
            return ComposeProjectSnapshot(
                id: key.id,
                name: key.name,
                workingDirectory: key.workingDirectory,
                containers: sortedMembers,
                isStandalone: key.isStandalone
            )
        }
        .sorted { lhs, rhs in
            if lhs.isStandalone != rhs.isStandalone { return !lhs.isStandalone }
            let nameComparison = lhs.name.localizedStandardCompare(rhs.name)
            if nameComparison != .orderedSame { return nameComparison == .orderedAscending }
            return (lhs.workingDirectory ?? "").localizedStandardCompare(rhs.workingDirectory ?? "") == .orderedAscending
        }
    }

    private struct GroupKey: Hashable {
        let id: String
        let name: String
        let workingDirectory: String?
        let isStandalone: Bool
    }

    private static func groupKey(for container: ProjectContainerSnapshot) -> GroupKey {
        guard let projectName = trimmed(container.projectName) else {
            return GroupKey(id: "standalone", name: "Standalone", workingDirectory: nil, isStandalone: true)
        }
        let workingDirectory = WorkingDirectoryPath.normalized(from: container.workingDirectory)
        return GroupKey(
            id: "compose|\(projectName.lowercased())|\(workingDirectory ?? "")",
            name: projectName,
            workingDirectory: workingDirectory,
            isStandalone: false
        )
    }

    private static func trimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let result = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? nil : result
    }
}
