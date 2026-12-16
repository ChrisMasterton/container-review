import Testing
@testable import ContainerReviewCore

@Test func projectHealthAndRuntimeKeepTheirIndependentPrecedence() throws {
    func project(_ states: [(state: String, status: String)]) throws -> ComposeProjectSnapshot {
        try #require(ComposeProjectGrouping.group(states.enumerated().map { index, state in
            ProjectContainerSnapshot(containerID: String(index), containerName: "service-\(index)",
                                     projectName: "Example", serviceName: nil, workingDirectory: nil,
                                     state: state.state, status: state.status, publishedPorts: [])
        }).first)
    }
    let partial = try project([("running", "Up (healthy)"), ("exited", "Exited")])
    #expect(partial.runtimeState.rawValue == "partial")
    #expect(partial.statusState.rawValue == "Needs Attention")
    #expect(ContainerIndicatorState(state: partial.runtimeState.rawValue, status: partial.statusState.rawValue) == .other)

    let unhealthy = try project([("running", "Up (healthy)"), ("exited", "Exited (unhealthy)")])
    #expect(unhealthy.runtimeState == .partial)
    #expect(unhealthy.statusState.rawValue == "Unhealthy")
    #expect(unhealthy.healthyCount == 1)
    #expect(unhealthy.unhealthyCount == 1)
    #expect(ContainerIndicatorState(state: unhealthy.runtimeState.rawValue, status: unhealthy.statusState.rawValue) == .unhealthy)

    // Health wording has always taken priority over runtime when choosing an indicator.
    #expect(ContainerIndicatorState(state: "exited", status: "Healthy") == .healthy)
    #expect(ContainerIndicatorState(state: "paused", status: "Paused") == .other)
}

@Test func runtimeClassificationIsExactAndDistinguishesStreamableStates() {
    #expect(ContainerRuntime("Running").isRunning)
    #expect(!ContainerRuntime("not running").isRunning)
    #expect(ContainerIndicatorState(state: "Running", status: "Up") == .running)
    for state in ["paused", "restarting"] {
        #expect(!ContainerRuntime(state).isRunning)
        #expect(ContainerRuntime(state).canStreamLogs)
    }
    #expect(!ContainerRuntime("exited").canStreamLogs)
}
