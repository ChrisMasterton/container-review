import Testing
@testable import ContainerReviewCore

@Test func composeProjectsGroupServicesByNameAndWorkingDirectory() {
    let projects = ComposeProjectGrouping.group([
        snapshot(id: "frontend", project: "Example", service: "frontend", directory: "/tmp/example", status: "Up"),
        snapshot(id: "backend", project: "Example", service: "backend", directory: "/tmp/example", status: "Up (healthy)")
    ])

    #expect(projects.count == 1)
    #expect(projects[0].name == "Example")
    #expect(projects[0].workingDirectory == "/tmp/example")
    #expect(projects[0].containers.map(\.displayName) == ["backend", "frontend"])
    #expect(projects[0].runningCount == 2)
    #expect(projects[0].healthyCount == 1)
}

@Test func composeProjectsWithMatchingNamesStayDistinctAcrossDirectories() {
    let projects = ComposeProjectGrouping.group([
        snapshot(id: "one", project: "Example", service: "web", directory: "/tmp/one"),
        snapshot(id: "two", project: "Example", service: "web", directory: "/tmp/two")
    ])

    #expect(projects.count == 2)
    #expect(Set(projects.compactMap(\.workingDirectory)) == ["/tmp/one", "/tmp/two"])
    #expect(Set(projects.map(\.id)).count == 2)
}

@Test func unlabeledContainersAppearInOneStandaloneGroup() {
    let projects = ComposeProjectGrouping.group([
        snapshot(id: "one", project: nil, service: nil, directory: nil),
        snapshot(id: "two", project: " ", service: nil, directory: nil)
    ])

    #expect(projects.count == 1)
    #expect(projects[0].name == "Standalone")
    #expect(projects[0].isStandalone)
    #expect(projects[0].containerCount == 2)
}

@Test func projectEndpointsDeduplicateIpv4AndIpv6Bindings() {
    let projects = ComposeProjectGrouping.group([
        snapshot(
            id: "web",
            project: "Example",
            service: "web",
            directory: "/tmp/example",
            ports: [
                DockerPublishedPort(hostAddress: "0.0.0.0", hostPort: 5173, containerPort: 5173, transportProtocol: "tcp"),
                DockerPublishedPort(hostAddress: "::", hostPort: 5173, containerPort: 5173, transportProtocol: "tcp")
            ]
        )
    ])

    #expect(projects[0].endpoints.count == 1)
    #expect(projects[0].endpoints[0].mappingText == "localhost:5173 → 5173/tcp")
    #expect(projects[0].endpoints[0].browserURL?.absoluteString == "http://localhost:5173")
    #expect(projects[0].endpoints[0].preferenceKey == "web|localhost|5173|tcp")
}

@Test func projectEndpointsKeepTCPAndUDPBindingsDistinct() {
    let project = ComposeProjectGrouping.group([
        snapshot(id: "web", project: "Example", service: "web", directory: "/tmp/example", ports: [
            DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8080, containerPort: 80, transportProtocol: "udp"),
            DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8080, containerPort: 80, transportProtocol: "tcp")
        ])
    ])[0]

    #expect(project.endpoints.count == 2)
    #expect(Set(project.endpoints.map(\.id)).count == 2)
    #expect(project.endpoints.first { $0.transportProtocol == "udp" }?.browserURL == nil)
    #expect(project.endpoints.first { $0.transportProtocol == "tcp" }?.browserURL != nil)
}

@Test func projectHTTPActionsHandleIPv6AndDoNotInferTLSFromPorts() throws {
    let project = ComposeProjectGrouping.group([
        snapshot(id: "web", project: "Example", service: "web", directory: "/tmp/example", ports: [
            DockerPublishedPort(hostAddress: "2001:db8::2", hostPort: 8443, containerPort: 443, transportProtocol: "tcp"),
            DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 443, containerPort: 80, transportProtocol: "tcp")
        ])
    ])[0]

    let ipv6 = try #require(project.endpoints.first { $0.hostPort == 8443 })
    #expect(ipv6.browserURL?.absoluteString == "http://[2001:db8::2]:8443")
    #expect(project.endpoints.first { $0.hostPort == 443 }?.browserURL?.scheme == "http")
}

@Test func projectEndpointsPreserveExplicitLoopbackBindings() throws {
    let project = ComposeProjectGrouping.group([
        snapshot(id: "web", project: "Example", service: "web", directory: "/tmp/example", ports: [
            DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8080, containerPort: 80, transportProtocol: "tcp"),
            DockerPublishedPort(hostAddress: "::1", hostPort: 8080, containerPort: 81, transportProtocol: "tcp")
        ])
    ])[0]

    #expect(project.endpoints.count == 2)
    #expect(Set(project.endpoints.map(\.id)).count == 2)
    #expect(Set(project.endpoints.compactMap { $0.browserURL?.absoluteString }) == [
        "http://127.0.0.1:8080", "http://[::1]:8080"
    ])
}

private func snapshot(
    id: String,
    project: String?,
    service: String?,
    directory: String?,
    status: String = "Up",
    ports: [DockerPublishedPort] = []
) -> ProjectContainerSnapshot {
    ProjectContainerSnapshot(
        containerID: id,
        containerName: "container-\(id)",
        projectName: project,
        serviceName: service,
        workingDirectory: directory,
        state: "running",
        status: status,
        publishedPorts: ports
    )
}
