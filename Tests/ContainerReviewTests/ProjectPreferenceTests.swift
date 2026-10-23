import Foundation
import ContainerReviewCore
import Testing
@testable import ContainerReview

@Test @MainActor func projectEndpointPreferencesSurviveReloadWithoutCrossingProjects() throws {
    let suite = "container-review-test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let projects = ComposeProjectGrouping.group(["one", "two"].map { directory in
        ProjectContainerSnapshot(
            containerID: directory, containerName: directory, projectName: "Example", serviceName: "web",
            workingDirectory: "/tmp/\(directory)", state: "running", status: "Up",
            publishedPorts: [
                DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8080, containerPort: 80, transportProtocol: "tcp"),
                DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8081, containerPort: 81, transportProtocol: "tcp")
            ]
        )
    })
    let store = ContainerStore(defaults: defaults)
    #expect(store.preferredEndpoint(for: projects[0]) == nil)
    store.setPreferredProjectEndpoint(projects[0].endpoints[1], for: projects[0])
    let reopened = ContainerStore(defaults: defaults)
    #expect(reopened.preferredEndpoint(for: projects[0])?.hostPort == 8081)
    #expect(reopened.preferredEndpoint(for: projects[1]) == nil)
}

@Test @MainActor func projectAppPreferencesOnlyUseBrowserEligibleEndpoints() throws {
    let suite = "container-review-test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let project = try #require(ComposeProjectGrouping.group([
        ProjectContainerSnapshot(
            containerID: "web", containerName: "web", projectName: "Example", serviceName: "web",
            workingDirectory: "/tmp/example", state: "running", status: "Up",
            publishedPorts: [
                DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 5353, containerPort: 53, transportProtocol: "udp"),
                DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8080, containerPort: 80, transportProtocol: "tcp")
            ]
        )
    ]).first)
    let store = ContainerStore(defaults: defaults)
    let udp = try #require(project.endpoints.first { $0.transportProtocol == "udp" })
    #expect(store.preferredEndpoint(for: project)?.hostPort == 8080)
    store.setPreferredProjectEndpoint(udp, for: project)
    #expect(store.preferredProjectEndpointKeys[project.id] == nil)
    #expect(store.preferredEndpoint(for: project)?.hostPort == 8080)
}

@Test @MainActor func explicitLoopbackPreferenceSurvivesReloadWithoutChoosingAnotherAddress() throws {
    let suite = "container-review-test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let project = try #require(ComposeProjectGrouping.group([
        ProjectContainerSnapshot(
            containerID: "web", containerName: "web", projectName: "Example", serviceName: "web",
            workingDirectory: "/tmp/example", state: "running", status: "Up",
            publishedPorts: [
                DockerPublishedPort(hostAddress: "127.0.0.1", hostPort: 8080, containerPort: 80, transportProtocol: "tcp"),
                DockerPublishedPort(hostAddress: "::1", hostPort: 8081, containerPort: 80, transportProtocol: "tcp")
            ]
        )
    ]).first)
    // Existing versions saved both loopback addresses as localhost. An ambiguous key needs a new choice.
    defaults.set(try JSONEncoder().encode([project.id: "web|localhost|80|tcp"]), forKey: "preferredProjectEndpointKeys")
    let store = ContainerStore(defaults: defaults)
    #expect(store.preferredEndpoint(for: project) == nil)
    let ipv6 = try #require(project.endpoints.first { $0.hostAddress == "::1" })
    store.setPreferredProjectEndpoint(ipv6, for: project)
    let reopened = ContainerStore(defaults: defaults)
    #expect(reopened.preferredEndpoint(for: project)?.hostAddress == "::1")
}

@Test(arguments: ["127.0.0.1", "::1"]) @MainActor
func previouslySavedLoopbackChoiceIsPreservedWhenUnambiguous(host: String) throws {
    let suite = "container-review-test-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let project = try #require(ComposeProjectGrouping.group([
        ProjectContainerSnapshot(
            containerID: "web", containerName: "web", projectName: "Example", serviceName: "web",
            workingDirectory: "/tmp/example", state: "running", status: "Up",
            publishedPorts: [
                DockerPublishedPort(hostAddress: host, hostPort: 8080, containerPort: 80, transportProtocol: "tcp"),
                DockerPublishedPort(hostAddress: host, hostPort: 8081, containerPort: 81, transportProtocol: "tcp")
            ]
        )
    ]).first)
    defaults.set(try JSONEncoder().encode([project.id: "web|localhost|81|tcp"]), forKey: "preferredProjectEndpointKeys")
    let store = ContainerStore(defaults: defaults)
    #expect(store.preferredEndpoint(for: project)?.hostPort == 8081)
    #expect(store.preferredEndpoint(for: project)?.browserURL?.host == host)
}
