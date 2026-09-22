import Foundation
import Testing
@testable import ContainerReviewCore

@Test func netstatParserCountsClientTimeWaitPerLocalAddress() {
    let output = """
    Active Internet connections (including servers)
    Proto Recv-Q Send-Q  Local Address          Foreign Address        (state)
    tcp4       0      0  192.168.68.75.55322    172.64.155.209.443     TIME_WAIT
    tcp4       0      0  192.168.68.75.55323    172.64.155.209.443     TIME_WAIT
    tcp4       0      0  192.168.68.75.55324    172.64.155.209.443     ESTABLISHED
    tcp6       0      0  ::1.61000              ::1.3000               TIME_WAIT
    tcp6       0      0  ::1.3000               ::1.61001              TIME_WAIT
    tcp4       0      0  127.0.0.1.8080         127.0.0.1.40000        TIME_WAIT
    tcp46      0      0  *.21118                *.*                    LISTEN
    """

    let counts = NetstatTimeWaitParser.countsByLocalAddress(output, localPorts: 32768...65535)

    #expect(counts == ["192.168.68.75": 2, "::1": 1])
}

@Test func socketPressureWarnsOnlyPastTheClockWrapWithHighTimeWait() {
    let range = 32768...65535
    let pastWrap = SocketPressure.tcpClockWrapUptime + 60
    let beforeWrap = SocketPressure.tcpClockWrapUptime - 60
    let high = ["192.168.68.75": 27_640, "::1": 10_062]
    let low = ["192.168.68.75": 2_000]

    #expect(SocketPressure(uptime: pastWrap, ephemeralPorts: range, timeWaitByLocalAddress: high).needsWarning)
    #expect(!SocketPressure(uptime: beforeWrap, ephemeralPorts: range, timeWaitByLocalAddress: high).needsWarning)
    #expect(!SocketPressure(uptime: pastWrap, ephemeralPorts: range, timeWaitByLocalAddress: low).needsWarning)
    #expect(!SocketPressure(uptime: pastWrap, ephemeralPorts: range, timeWaitByLocalAddress: [:]).needsWarning)
}

@Test func socketPressureMessageNamesTheBusiestAddress() throws {
    let pressure = SocketPressure(
        uptime: 50.5 * 86_400,
        ephemeralPorts: 32768...65535,
        timeWaitByLocalAddress: ["192.168.68.75": 27_640, "::1": 10_062]
    )

    let message = try #require(pressure.warning?.message)
    #expect(pressure.busiestLocalAddress?.address == "192.168.68.75")
    #expect(message.contains("up 50 days"))
    #expect(message.contains("on 192.168.68.75"))
    #expect(message.contains("(84%)"))
}

@Test func uptimeWarningStartsAtThirtyDaysAndEscalatesPastTheWrap() throws {
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    let day: TimeInterval = 86_400

    #expect(UptimeWarning.warning(uptime: 29.9 * day, now: now) == nil)

    let soon = try #require(UptimeWarning.warning(uptime: 30 * day, now: now))
    let wrapDate = now.addingTimeInterval(SocketPressure.tcpClockWrapUptime - 30 * day)
    #expect(soon.title == "Restart soon")
    #expect(soon.message.contains("up 30 days"))
    #expect(soon.message.contains(wrapDate.formatted(date: .abbreviated, time: .shortened)))

    let needed = try #require(UptimeWarning.warning(uptime: 50.5 * day, now: now))
    #expect(needed.title == "Restart needed")
    #expect(needed.message.contains("up 50 days"))
}
