import ContainerReviewCore
import Foundation

struct ContainerSummary: Identifiable, Equatable, Sendable {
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
        ContainerRuntime(state).isRunning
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

struct ContainerDetail: Equatable, Sendable {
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

struct PortMapping: Identifiable, Equatable, Sendable {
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

struct MountInfo: Identifiable, Equatable, Sendable {
    var id: String { destination }
    let source: String
    let destination: String
}

struct NetworkInfo: Identifiable, Equatable, Sendable {
    var id: String { name }
    let name: String
    let ipAddress: String
}
