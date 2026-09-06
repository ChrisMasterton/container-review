import Foundation
import Testing
@testable import ContainerReview

// Opt in with a locally cached image containing /bin/sh; no image pulls or published ports.
@Test(.enabled(if: ProcessInfo.processInfo.environment["CONTAINER_REVIEW_TEST_IMAGE"] != nil), .timeLimit(.minutes(1)))
@MainActor func inspectionsAndStopsKeepTheirOwnContainerIdentity() async throws {
    let image = try #require(ProcessInfo.processInfo.environment["CONTAINER_REVIEW_TEST_IMAGE"])
    var ids: [String] = []
    func cleanup() async {
        for id in ids {
            _ = try? await ToolRunner.run(DockerRunner.docker, arguments: ["rm", "--force", "--volumes", id])
        }
    }
    do {
        for label in ["first", "second"] {
            let output = try await ToolRunner.run(DockerRunner.docker, arguments: [
                "run", "--detach", "--pull", "never", "--network", "none",
                "--name", "container-review-test-\(UUID().uuidString.lowercased())",
                "--entrypoint", "/bin/sh", image, "-c",
                "trap 'exit 0' TERM; echo \(label)-stdout; echo \(label)-stderr >&2; sleep 60 & wait"
            ])
            ids.append(try output.checked(command: "create test container").trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let store = ContainerStore()
        await store.refreshActive()
        let first = try #require(store.containers.first { $0.id == ids[0] })
        let second = try #require(store.containers.first { $0.id == ids[1] })
        #expect(store.mode == .projects)
        let project = try #require(store.projects.first { project in
            project.containers.contains { $0.containerID == first.id }
        })
        store.selectedProjectID = project.id
        let firstInspection = ContainerInspection(id: first.id)
        let secondInspection = ContainerInspection(id: second.id)
        store.selectedContainerID = first.id
        let firstLoad = Task { await firstInspection.refreshDetails(); await firstInspection.refreshLogs() }
        store.selectedContainerID = second.id
        await secondInspection.refreshDetails()
        await secondInspection.refreshLogs()
        await firstLoad.value
        #expect(store.selectedContainerID == second.id)
        #expect(firstInspection.detail?.fullID == first.id)
        #expect(secondInspection.detail?.fullID == second.id)
        #expect(firstInspection.logs.contains("first-stdout"))
        #expect(firstInspection.logs.contains("first-stderr"))
        #expect(!secondInspection.logs.contains("first-"))
        #expect(secondInspection.logs.contains("second-stderr"))

        await store.stop(first)
        #expect(store.actionError == nil)
        #expect(store.selectedContainerID == second.id)
        #expect(store.scope == .running)
        #expect(store.selectedProjectID == project.id)
        #expect(store.selectedProject?.containers.contains { $0.containerID == first.id } == true)
        #expect(try await !DockerRunner.inspect(id: first.id).isRunning)
        await store.stop(second)
        #expect(store.scope == .all)
        #expect(store.selectedContainerID == second.id)
        #expect(store.selectedContainer?.isRunning == false)
        #expect(store.selectedProject?.containers.first { $0.containerID == second.id }?.isRunning == false)
        await secondInspection.refreshDetails()
        #expect(secondInspection.detail?.isRunning == false)
    } catch {
        await cleanup()
        throw error
    }
    await cleanup()
}
