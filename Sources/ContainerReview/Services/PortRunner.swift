import ContainerReviewCore
import Foundation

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
