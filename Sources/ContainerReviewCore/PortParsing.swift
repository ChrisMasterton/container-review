import Foundation

public struct LsofListener: Identifiable, Equatable, Sendable {
    public var id: String { "\(pid)-\(fileDescriptor)-\(address)-\(port)" }

    public let command: String
    public let pid: Int
    public let user: String
    public let fileDescriptor: String
    public let family: String
    public let endpoint: String
    public let address: String
    public let port: Int
}

public enum LsofListenParser {
    public static func parse(_ output: String) -> [LsofListener] {
        output
            .split(separator: "\n", omittingEmptySubsequences: true)
            .dropFirst()
            .compactMap(parseLine)
    }

    private static func parseLine(_ line: Substring) -> LsofListener? {
        let parts = line.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: true)
        guard parts.count >= 9, let pid = Int(parts[1]) else { return nil }
        guard let endpoint = parts[8].split(separator: " ", maxSplits: 1).first else { return nil }
        guard let parsedEndpoint = parseEndpoint(String(endpoint)) else { return nil }

        return LsofListener(
            command: String(parts[0]),
            pid: pid,
            user: String(parts[2]),
            fileDescriptor: String(parts[3]),
            family: String(parts[4]),
            endpoint: String(endpoint),
            address: parsedEndpoint.address,
            port: parsedEndpoint.port
        )
    }

    private static func parseEndpoint(_ endpoint: String) -> (address: String, port: Int)? {
        if endpoint.hasPrefix("[") {
            guard let closeBracket = endpoint.firstIndex(of: "]") else { return nil }
            let address = String(endpoint[endpoint.index(after: endpoint.startIndex)..<closeBracket])
            let remainder = endpoint[endpoint.index(after: closeBracket)...]
            guard remainder.hasPrefix(":"), let port = Int(remainder.dropFirst()) else { return nil }
            return (address, port)
        }

        guard let separator = endpoint.lastIndex(of: ":") else { return nil }
        let address = String(endpoint[..<separator])
        let portText = endpoint[endpoint.index(after: separator)...]
        guard let port = Int(portText) else { return nil }
        return (address, port)
    }
}

public struct DockerPublishedPort: Equatable, Hashable, Sendable {
    public let hostAddress: String
    public let hostPort: Int
    public let containerPort: Int?
    public let transportProtocol: String?

    public init(
        hostAddress: String,
        hostPort: Int,
        containerPort: Int? = nil,
        transportProtocol: String? = nil
    ) {
        self.hostAddress = hostAddress
        self.hostPort = hostPort
        self.containerPort = containerPort
        self.transportProtocol = transportProtocol
    }
}

public enum DockerPublishedPortParser {
    public static func parse(_ value: String) -> [DockerPublishedPort] {
        value
            .split(separator: ",", omittingEmptySubsequences: true)
            .flatMap { parseMapping(String($0).trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    private static func parseMapping(_ value: String) -> [DockerPublishedPort] {
        guard let arrow = value.range(of: "->") else { return [] }
        let hostSide = String(value[..<arrow.lowerBound])
        let containerSide = String(value[arrow.upperBound...])
        let containerParts = containerSide.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false)
        guard let containerPortText = containerParts.first,
              let containerPorts = portRange(String(containerPortText)) else { return [] }
        let transportProtocol = containerParts.count == 2 ? String(containerParts[1]) : nil

        let address: String
        let hostPortText: String
        if hostSide.hasPrefix("[") {
            guard let closeBracket = hostSide.firstIndex(of: "]") else { return [] }
            address = String(hostSide[hostSide.index(after: hostSide.startIndex)..<closeBracket])
            let remainder = hostSide[hostSide.index(after: closeBracket)...]
            guard remainder.hasPrefix(":") else { return [] }
            hostPortText = String(remainder.dropFirst())
        } else {
            guard let separator = hostSide.lastIndex(of: ":") else { return [] }
            address = String(hostSide[..<separator])
            hostPortText = String(hostSide[hostSide.index(after: separator)...])
        }

        guard let hostPorts = portRange(hostPortText), hostPorts.count == containerPorts.count else { return [] }
        return zip(hostPorts, containerPorts).map { hostPort, containerPort in
            DockerPublishedPort(
                hostAddress: address,
                hostPort: hostPort,
                containerPort: containerPort,
                transportProtocol: transportProtocol
            )
        }
    }

    private static func portRange(_ value: String) -> ClosedRange<Int>? {
        let parts = value.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = parts.first, let lower = Int(first),
              let upper = parts.count == 1 ? lower : Int(parts[1]),
              (1...65535).contains(lower), (lower...65535).contains(upper) else { return nil }
        return lower...upper
    }
}
