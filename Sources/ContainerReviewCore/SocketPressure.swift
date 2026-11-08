import Foundation

public struct SystemWarning: Equatable, Sendable {
    public let title: String
    public let message: String
}

public enum UptimeWarning {
    public enum State: Equatable, Sendable {
        case normal
        case restartSoon
        case restartNeeded
    }

    /// Uptime after which we suggest restarting ahead of the TCP clock wrap.
    public static let restartSoonUptime: TimeInterval = 30 * 86_400

    public static func state(uptime: TimeInterval) -> State {
        if uptime >= SocketPressure.tcpClockWrapUptime { return .restartNeeded }
        return uptime >= restartSoonUptime ? .restartSoon : .normal
    }

    public static func warning(uptime: TimeInterval, now: Date) -> SystemWarning? {
        let days = Int(uptime / 86_400)
        switch state(uptime: uptime) {
        case .normal:
            return nil
        case .restartNeeded:
            return SystemWarning(
                title: "Restart needed",
                message: "This Mac has been up \(days) days, past the 49.7 days when macOS's TCP clock "
                    + "wraps. TIME_WAIT sockets can stop expiring until the next restart, which slowly "
                    + "uses up ports. Restart the Mac to reset it."
            )
        case .restartSoon:
            let wrapDate = now.addingTimeInterval(SocketPressure.tcpClockWrapUptime - uptime)
            return SystemWarning(
                title: "Restart soon",
                message: "This Mac has been up \(days) days. At 49.7 days, macOS's TCP clock wraps and "
                    + "TIME_WAIT sockets can stop expiring until the next restart, which slowly uses up "
                    + "ports. Restart before \(wrapDate.formatted(date: .abbreviated, time: .shortened)) "
                    + "to avoid it."
            )
        }
    }
}

/// TIME_WAIT sockets holding ephemeral ports, grouped by local address.
public struct SocketPressure: Equatable, Sendable {
    public enum State: Equatable, Sendable {
        case normal
        case portPressure
    }

    /// macOS keeps its TCP clock as a 32-bit millisecond counter, which wraps after about 49.7 days
    /// of uptime. After the wrap, TIME_WAIT sockets can stop expiring until the Mac restarts.
    public static let tcpClockWrapUptime: TimeInterval = 4_294_967.296
    /// Share of the ephemeral range one local address may hold in TIME_WAIT before we warn.
    public static let highTimeWaitFraction = 0.25

    public let uptime: TimeInterval
    public let ephemeralPorts: ClosedRange<Int>
    public let timeWaitByLocalAddress: [String: Int]

    public init(uptime: TimeInterval, ephemeralPorts: ClosedRange<Int>, timeWaitByLocalAddress: [String: Int]) {
        self.uptime = uptime
        self.ephemeralPorts = ephemeralPorts
        self.timeWaitByLocalAddress = timeWaitByLocalAddress
    }

    public var isPastTCPClockWrap: Bool {
        uptime >= Self.tcpClockWrapUptime
    }

    public var busiestLocalAddress: (address: String, count: Int)? {
        timeWaitByLocalAddress
            .max { ($0.value, $1.key) < ($1.value, $0.key) }
            .map { ($0.key, $0.value) }
    }

    public var busiestFraction: Double {
        Double(busiestLocalAddress?.count ?? 0) / Double(ephemeralPorts.count)
    }

    public var state: State {
        isPastTCPClockWrap && busiestFraction >= Self.highTimeWaitFraction ? .portPressure : .normal
    }

    public var needsWarning: Bool { state == .portPressure }

    public var warning: SystemWarning? {
        guard needsWarning, let busiest = busiestLocalAddress else { return nil }
        let days = Int(uptime / 86_400)
        let percent = Int((busiestFraction * 100).rounded())
        return SystemWarning(
            title: "TCP port pressure",
            message: "This Mac has been up \(days) days. After 49.7 days, macOS's TCP clock wraps and "
                + "TIME_WAIT sockets can stop expiring. \(busiest.count.formatted()) of "
                + "\(ephemeralPorts.count.formatted()) ephemeral ports on \(busiest.address) are in "
                + "TIME_WAIT (\(percent)%). Restart the Mac to free them."
        )
    }
}

public enum NetstatTimeWaitParser {
    /// Counts TIME_WAIT sockets per local address in `netstat -an -p tcp` output, keeping only
    /// sockets whose local port is in `localPorts`. Server-side sockets hold the listener's port,
    /// not an ephemeral one, so they are left out.
    public static func countsByLocalAddress(_ output: String, localPorts: ClosedRange<Int>) -> [String: Int] {
        var counts: [String: Int] = [:]
        for line in output.split(separator: "\n", omittingEmptySubsequences: true) {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count >= 6, fields[0].hasPrefix("tcp"), fields[5] == "TIME_WAIT" else { continue }
            let local = fields[3]
            guard let separator = local.lastIndex(of: "."),
                  let port = Int(local[local.index(after: separator)...]),
                  localPorts.contains(port) else { continue }
            counts[String(local[..<separator]), default: 0] += 1
        }
        return counts
    }
}
