import ContainerReviewCore
import Foundation

struct DockerPSRecord: Decodable {
    let id: String
    let image: String?
    let names: String?
    let ports: String?
    let runningFor: String?
    let status: String?
    let state: String
    let labels: [String: String]?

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
            labels: labels?.filter { !$0.value.isEmpty } ?? [:]
        )
    }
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
        let stopTimeout: Int?
        let labels: [String: String]?

        enum CodingKeys: String, CodingKey {
            case image = "Image"
            case stopTimeout = "StopTimeout"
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
