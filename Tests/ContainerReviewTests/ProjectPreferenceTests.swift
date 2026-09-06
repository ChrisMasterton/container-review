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
