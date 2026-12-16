import Combine
import ContainerReviewCore
import Foundation
import Testing
@testable import ContainerReview

@Test(.timeLimit(.minutes(1))) @MainActor
func sameSourceRefreshesJoinEvenWhenTheOwnerIsCancelled() async throws {
    let request = HeldRequest<[ContainerSummary]>()
    var loads = 0
    let container = try stateMachineContainer("a")
    let store = ContainerStore(loadContainers: {
        loads += 1
        return try await request.load()
    })
    let original = Task { await store.refreshActive() }
    await request.started.wait()
    original.cancel()
    store.mode = .containers // Projects and Containers use the same snapshot.
    let release = Task { request.finish(.success([container])) }
    await store.refreshActive()
    await original.value
    await release.value

    #expect(loads == 1)
    #expect(store.containers == [container])
    #expect(!store.isRefreshing)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func stopWaitsForRefreshAndKeepsItsTargetWhileSelectionChanges() async throws {
    let a = try stateMachineContainer("a")
    let b = try stateMachineContainer("b")
    let stoppedA = try stateMachineContainer("a", state: "exited")
    let stoppedB = try stateMachineContainer("b", state: "exited")
    let olderSnapshot = HeldRequest<[ContainerSummary]>()
    let stopCommand = HeldRequest<Void>()
    let verification = HeldRequest<ContainerDetail>()
    let postStopSnapshot = HeldRequest<[ContainerSummary]>()
    let stopRequested = AsyncSignal()
    var loads = 0
    var portLoads = 0
    var stoppedIDs: [String] = []
    var inspectedIDs: [String] = []
    let store = ContainerStore(loadContainers: {
        loads += 1
        switch loads {
        case 1: return [a, b]
        case 2: return try await olderSnapshot.load()
        case 3: return try await postStopSnapshot.load()
        default: return [stoppedA, stoppedB]
        }
    }, loadPortListeners: {
        portLoads += 1
        return []
    }, sendStop: { id in
        stoppedIDs.append(id)
        if stoppedIDs.count == 1 { try await stopCommand.load() }
    }, verifyStopped: { id in
        inspectedIDs.append(id)
        if inspectedIDs.count == 1 { return try await verification.load() }
        return stateMachineDetail(id, running: false)
    })
    let observation = store.$stopState.sink { state in
        if case .waitingForRefresh = state { stopRequested.signal() }
    }
    defer { observation.cancel() }

    await store.refreshActive()
    store.selectedContainerID = a.id
    let refresh = Task { await store.refreshActive() }
    await olderSnapshot.started.wait()
    let stop = Task { await store.stop(a) }
    await stopRequested.wait()
    #expect(store.isStopping && store.isRefreshing)
    #expect(stoppedIDs.isEmpty)

    store.selectedContainerID = b.id
    store.mode = .ports
    await store.refreshActive() // Blocked, not queued.
    await store.stop(b) // The global stop guard also rejects another target.
    #expect(loads == 2)
    olderSnapshot.finish(.success([a, b]))
    await stopCommand.started.wait()
    #expect(store.stopState == .stopping(containerID: a.id))
    #expect(!store.isRefreshing)
    #expect(portLoads == 0)

    stopCommand.finish(.success(()))
    await verification.started.wait()
    #expect(store.stopState == .verifying(containerID: a.id))
    verification.finish(.success(stateMachineDetail(a.id, running: false)))
    await postStopSnapshot.started.wait()
    #expect(store.stopState == .reloading(containerID: a.id))
    #expect(store.containerState.isLoading)
    #expect(!store.isRefreshing)
    postStopSnapshot.finish(.success([stoppedA, b]))
    await stop.value
    await refresh.value

    #expect(stoppedIDs == [a.id])
    #expect(inspectedIDs == [a.id])
    #expect(store.selectedContainerID == b.id)
    #expect(store.scope == .running)
    #expect(store.containers == [b])
    #expect(store.stopState == .idle)
    #expect(loads == 3)

    await store.stop(b)
    #expect(store.scope == .all)
    #expect(store.selectedContainerID == b.id)
    #expect(store.selectedContainer?.isRunning == false)
    #expect(stoppedIDs == [a.id, b.id])
    #expect(portLoads == 0)
}

@Test(arguments: [false, true]) @MainActor
func failedStopsReleaseTheGateAndKeepTheAlertUntilDismissed(failVerification: Bool) async throws {
    let container = try stateMachineContainer("a")
    var shouldFail = true
    var loads = 0
    let store = ContainerStore(loadContainers: {
        loads += 1
        return [container]
    }, sendStop: { _ in
        if shouldFail && !failVerification { throw stateMachineError("stop failed") }
    }, verifyStopped: { id in
        if shouldFail { throw stateMachineError("verification failed") }
        return stateMachineDetail(id, running: false)
    })
    await store.refreshActive()
    store.selectedContainerID = container.id
    await store.stop(container)
    let message = failVerification ? "verification failed" : "stop failed"
    #expect(store.actionError == message)
    #expect(!store.isStopping)
    #expect(loads == 1)
    #expect(store.scope == .running)
    #expect(store.selectedContainerID == container.id)

    shouldFail = false
    await store.stop(container)
    #expect(loads == 2)
    #expect(store.actionError == message)
    store.dismissActionError()
    #expect(store.actionError == nil)
}

@Test @MainActor func inventoryFailureAfterAStopIsAListError() async throws {
    let container = try stateMachineContainer("a")
    var loads = 0
    let store = ContainerStore(loadContainers: {
        loads += 1
        if loads > 1 { throw stateMachineError("list failed") }
        return [container]
    }, sendStop: { _ in }, verifyStopped: { stateMachineDetail($0, running: false) })
    await store.refreshActive()
    store.selectedContainerID = container.id
    store.selectedProjectID = store.projects.first?.id
    await store.stop(container)

    #expect(store.actionError == nil)
    #expect(store.containerError == "list failed")
    #expect(store.containers.isEmpty)
    #expect(store.selectedContainerID == nil)
    #expect(store.selectedProjectID == nil)
    #expect(store.scope == .all)
    #expect(!store.isStopping)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func listFailureRemainsVisibleDuringRetryAndSuccessfulEmptyResultClearsIt() async throws {
    let request = HeldRequest<[ContainerSummary]>()
    let container = try stateMachineContainer("a")
    var loads = 0
    let store = ContainerStore(loadContainers: {
        loads += 1
        switch loads {
        case 1: return [container]
        case 2: throw stateMachineError("Docker unavailable")
        default: return try await request.load()
        }
    })
    await store.refreshActive()
    store.selectedContainerID = container.id
    store.selectedProjectID = store.projects.first?.id
    await store.refreshActive()
    #expect(store.selectedContainerID == nil)
    #expect(store.selectedProjectID == nil)

    let retry = Task { await store.refreshActive() }
    await request.started.wait()
    #expect(store.containerState.isLoading)
    #expect(store.projectListState == .failure("Docker unavailable"))
    request.finish(.success([]))
    await retry.value
    #expect(store.containerError == nil)
    #expect(store.projectListState == .empty)
}

@Test @MainActor func searchDoesNotReconcileSelectionButScopeAndSnapshotsDo() async throws {
    let running = try stateMachineContainer("a")
    let stopped = try stateMachineContainer("b", state: "exited")
    var snapshot = [running, stopped]
    let store = ContainerStore(loadContainers: { snapshot })
    store.scope = .all
    await store.refreshActive()
    store.selectedContainerID = stopped.id
    store.selectedProjectID = store.projects.first?.id
    let projectID = store.selectedProjectID
    store.query = "no matching container"
    store.projectQuery = "no matching project"
    #expect(store.containerListState == .noMatches)
    #expect(store.projectListState == .noMatches)
    #expect(store.selectedContainerID == stopped.id)
    #expect(store.selectedProjectID == projectID)

    store.scope = .running
    #expect(store.selectedContainerID == nil)
    #expect(store.selectedProjectID == projectID)
    store.selectedContainerID = running.id
    snapshot = []
    await store.refreshActive()
    #expect(store.selectedContainerID == nil)
    #expect(store.selectedProjectID == nil)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func detailRefreshRetainsDataAndSuppressesASupersededFailure() async {
    let request = HeldRequest<ContainerDetail>()
    let running = stateMachineDetail("a", running: true)
    let stopped = stateMachineDetail("a", running: false)
    var loads = 0
    let inspection = ContainerInspection(id: "a", loadDetails: { _ in
        loads += 1
        switch loads {
        case 1: return running
        case 2: return try await request.load()
        default: return stopped
        }
    })
    await inspection.refreshDetails()
    let refresh = Task { await inspection.refreshDetails() }
    await request.started.wait()
    #expect(inspection.detail == running)
    #expect(inspection.isLoadingDetail)
    await inspection.refreshDetails()
    request.finish(.failure(stateMachineError("superseded error")))
    await refresh.value
    #expect(loads == 3)
    #expect(inspection.detail == stopped)
    #expect(inspection.detailError == nil)
    #expect(!inspection.isLoadingDetail)
}

@Test(.timeLimit(.minutes(1))) @MainActor
func sameTailLogRequestsAreIgnoredAndFailuresClearPreviousOutput() async {
    let request = HeldRequest<String>()
    var loads = 0
    let inspection = ContainerInspection(id: "a", loadLogs: { _, _ in
        loads += 1
        switch loads {
        case 1: return "previous output"
        case 2: return try await request.load()
        default: return "new output"
        }
    })
    await inspection.refreshLogs()
    let refresh = Task { await inspection.refreshLogs() }
    await request.started.wait()
    #expect(inspection.logs == "previous output")
    await inspection.refreshLogs()
    #expect(loads == 2)
    request.finish(.failure(stateMachineError("logs failed")))
    await refresh.value
    #expect(inspection.logs.isEmpty)
    #expect(inspection.logsError == "logs failed")
    #expect(!inspection.isLoadingLogs)
    await inspection.refreshLogs()
    #expect(inspection.logs == "new output")
    #expect(inspection.logsError == nil)
}

@Test @MainActor func listenerAndPressureFailuresRemainIndependent() async throws {
    let listeners = LsofListenParser.parse("""
    COMMAND PID USER FD TYPE DEVICE SIZE/OFF NODE NAME
    example 123 test 7u IPv4 0x123 0t0 TCP 127.0.0.1:8080 (LISTEN)
    """)
    let pressure = SocketPressure(uptime: SocketPressure.tcpClockWrapUptime + 1,
                                  ephemeralPorts: 1000...1999, timeWaitByLocalAddress: ["127.0.0.1": 250])
    var listenerFails = false
    var pressureFails = true
    let store = ContainerStore(loadPortListeners: {
        if listenerFails { throw stateMachineError("listeners failed") }
        return listeners
    }, loadSocketPressure: {
        if pressureFails { throw stateMachineError("pressure failed") }
        return pressure
    })
    store.mode = .ports
    await store.refreshActive()
    #expect(store.portListeners == listeners)
    #expect(store.portError == nil)
    #expect(store.socketPressure == nil)
    #expect(store.socketPressureError == "pressure failed")
    store.selectedPortID = try #require(listeners.first).id
    store.portQuery = "no matching listener"
    #expect(store.portListState == .noMatches)
    #expect(store.selectedPort != nil)

    listenerFails = true
    pressureFails = false
    await store.refreshActive()
    #expect(store.portListeners.isEmpty)
    #expect(store.selectedPortID == nil)
    #expect(store.portError == "listeners failed")
    #expect(store.socketPressure == pressure)
    #expect(store.socketPressureError == nil)
    #expect(store.systemWarning?.title == "TCP port pressure")
}

@Test(.timeLimit(.minutes(1))) @MainActor
func switchingAwayFromPortsFinishesMeasurementBeforeLoadingContainers() async throws {
    let measurement = HeldRequest<SocketPressure>()
    var events: [String] = []
    let store = ContainerStore(loadContainers: {
        events.append("containers")
        return []
    }, loadPortListeners: {
        events.append("listeners")
        return []
    }, loadSocketPressure: {
        events.append("pressure")
        return try await measurement.load()
    })
    store.mode = .ports
    let refresh = Task { await store.refreshActive() }
    await measurement.started.wait()
    store.mode = .projects
    let release = Task {
        measurement.finish(.success(SocketPressure(uptime: 0, ephemeralPorts: 1000...1999,
                                                  timeWaitByLocalAddress: [:])))
    }
    await store.refreshActive()
    await refresh.value
    await release.value
    #expect(events == ["listeners", "pressure", "containers"])
    #expect(!store.isRefreshing)
}

@Test func measuredPressureOverridesUptimeOnlyOnPorts() {
    let uptime = SocketPressure.tcpClockWrapUptime + 1
    let pressure = SocketPressure(uptime: uptime, ephemeralPorts: 1000...1999,
                                  timeWaitByLocalAddress: ["127.0.0.1": 250])
    let now = Date(timeIntervalSince1970: 1_790_000_000)
    #expect(SystemWarningState(mode: .ports, uptime: uptime, pressure: pressure, now: now).warning?.title
            == "TCP port pressure")
    #expect(SystemWarningState(mode: .containers, uptime: uptime, pressure: pressure, now: now).warning?.title
            == "Restart needed")
    #expect(SystemWarningState(mode: .ports, uptime: uptime, pressure: nil, now: now).warning?.title
            == "Restart needed")
}

@MainActor private final class AsyncSignal {
    private var signalled = false
    private var waiter: CheckedContinuation<Void, Never>?

    func wait() async {
        if signalled { return }
        await withCheckedContinuation { waiter = $0 }
    }

    func signal() {
        signalled = true
        waiter?.resume()
        waiter = nil
    }
}

@MainActor private final class HeldRequest<Value: Sendable> {
    let started = AsyncSignal()
    private var continuation: CheckedContinuation<Value, any Error>?

    func load() async throws -> Value {
        try await withCheckedThrowingContinuation {
            continuation = $0
            started.signal()
        }
    }

    func finish(_ result: Result<Value, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
    }
}

private func stateMachineContainer(_ id: String, state: String = "running") throws -> ContainerSummary {
    let record = "{\"ID\":\"\(id)\",\"State\":\"\(state)\",\"Names\":\"\(id)\"}"
    return try #require(DockerRunner.parseContainers(record).first)
}

private func stateMachineDetail(_ id: String, running: Bool) -> ContainerDetail {
    ContainerDetail(fullID: id, image: "image", imageID: "image-id", command: "command", created: "today",
                    state: running ? "running" : "exited", isRunning: running, startedAt: nil,
                    restartPolicy: "no", labels: [:], ports: [], mounts: [], networks: [])
}

private func stateMachineError(_ message: String) -> CommandError {
    .commandFailed(command: "test", detail: message)
}

@Test(arguments: [true, false]) @MainActor
func timedOutStopRechecksDockerAndRefreshesWithoutRetrying(verified: Bool) async throws {
    let target = try stateMachineContainer("target")
    var commands = 0
    var inspections = 0
    var loads = 0
    let store = ContainerStore(loadContainers: {
        loads += 1
        if loads == 1 { return [target] }
        return [try stateMachineContainer("target", state: verified ? "exited" : "running")]
    }, sendStop: { id in
        #expect(id == "target")
        commands += 1
        throw CommandError.timedOut(command: "docker stop")
    }, verifyStopped: { id in
        inspections += 1
        #expect(id == "target")
        if !verified { throw stateMachineError("Still running") }
        return stateMachineDetail(id, running: false)
    })
    await store.refreshActive()
    store.selectedContainerID = target.id
    await store.stop(target)
    #expect(commands == 1)
    #expect(inspections == 1)
    #expect(loads == 2)
    #expect(!store.isStopping)
    #expect(store.selectedContainer?.isRunning == !verified)
    if verified {
        #expect(store.actionError == nil)
        #expect(store.scope == .all)
    } else {
        #expect(store.actionError?.contains("timed out") == true)
        #expect(store.actionError?.contains("Still running") == true)
        #expect(store.scope == .running)
    }
}
