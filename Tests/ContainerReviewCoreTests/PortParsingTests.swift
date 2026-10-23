import Testing
@testable import ContainerReviewCore

@Test func lsofParserReadsIpv4AndIpv6Listeners() {
    let output = """
    COMMAND     PID  USER   FD   TYPE             DEVICE SIZE/OFF NODE NAME
    node      86879 chris   13u  IPv6 0xfe6cefdf75dc1650      0t0  TCP *:3000 (LISTEN)
    Discord   21562 chris   39u  IPv4 0x6d581897bb3ad8ba      0t0  TCP 127.0.0.1:6463 (LISTEN)
    node      32739 chris   16u  IPv6 0x15575e138f1cc324      0t0  TCP [::1]:5173 (LISTEN)
    """

    let listeners = LsofListenParser.parse(output)

    #expect(listeners.count == 3)
    #expect(listeners[0].command == "node")
    #expect(listeners[0].pid == 86879)
    #expect(listeners[0].address == "*")
    #expect(listeners[0].port == 3000)
    #expect(listeners[2].address == "::1")
    #expect(listeners[2].port == 5173)
}

@Test func dockerPublishedPortParserIgnoresUnpublishedContainerPorts() {
    let ports = DockerPublishedPortParser.parse(
        "0.0.0.0:3000->3000/tcp, [::]:3000->3000/tcp, 80/tcp"
    )

    #expect(ports == [
        DockerPublishedPort(hostAddress: "0.0.0.0", hostPort: 3000, containerPort: 3000, transportProtocol: "tcp"),
        DockerPublishedPort(hostAddress: "::", hostPort: 3000, containerPort: 3000, transportProtocol: "tcp")
    ])
}

@Test func dockerPublishedPortParserExpandsDockersCompactRanges() {
    // The IPv4 fields were captured from docker ps; the IPv6 range also covers remapped host ports.
    let ports = DockerPublishedPortParser.parse(
        "127.0.0.1:48361-48363->48361-48363/tcp, 127.0.0.1:48361->48361/udp, [::]:49361-49363->48361-48363/tcp"
    )

    #expect(ports == [
        DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 48361, containerPort: 48361, transportProtocol: "tcp"),
        DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 48362, containerPort: 48362, transportProtocol: "tcp"),
        DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 48363, containerPort: 48363, transportProtocol: "tcp"),
        DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 48361, containerPort: 48361, transportProtocol: "udp"),
        DockerPublishedPort(hostAddress: "::", hostPort: 49361, containerPort: 48361, transportProtocol: "tcp"),
        DockerPublishedPort(hostAddress: "::", hostPort: 49362, containerPort: 48362, transportProtocol: "tcp"),
        DockerPublishedPort(hostAddress: "::", hostPort: 49363, containerPort: 48363, transportProtocol: "tcp")
    ])
}

@Test func dockerPublishedPortParserRejectsInvalidOrMismatchedRanges() {
    for mapping in [
        "127.0.0.1:8082-8080->80-82/tcp",
        "127.0.0.1:65535-65536->80-81/tcp",
        "127.0.0.1:8080-8082->80-81/tcp"
    ] {
        #expect(DockerPublishedPortParser.parse(mapping).isEmpty)
    }
}
