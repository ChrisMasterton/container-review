import Foundation

public enum ContainerRuntime: String, Sendable {
    case running, paused, restarting, exited, other

    public init(_ state: String) {
        self = Self(rawValue: state.lowercased()) ?? .other
    }

    public var isRunning: Bool { self == .running }
    public var canStreamLogs: Bool { isRunning || self == .paused || self == .restarting }
}

/// Docker owns the lifecycle. These states classify each new snapshot without inventing transitions.
public enum ContainerHealthState: Equatable, Sendable {
    case unspecified
    case healthy
    case unhealthy

    public init(status: String) {
        if status.localizedCaseInsensitiveContains("unhealthy") { self = .unhealthy }
        else if status.localizedCaseInsensitiveContains("healthy") { self = .healthy }
        else { self = .unspecified }
    }
}

public enum ContainerIndicatorState: Equatable, Sendable {
    case unhealthy
    case healthy
    case running
    case exited
    case other

    public init(state: String, status: String) {
        switch ContainerHealthState(status: status) {
        case .unhealthy: self = .unhealthy
        case .healthy: self = .healthy
        case .unspecified:
            let runtime = ContainerRuntime(state)
            if runtime.isRunning { self = .running }
            else if runtime == .exited { self = .exited }
            else { self = .other }
        }
    }
}

public enum ProjectRuntimeState: String, Sendable {
    case running
    case exited
    case partial
}

public enum ProjectStatusState: String, Sendable {
    case unhealthy = "Unhealthy"
    case stopped = "Stopped"
    case needsAttention = "Needs Attention"
    case healthy = "Healthy"
    case running = "Running"
}

extension ComposeProjectSnapshot {
    public var runtimeState: ProjectRuntimeState {
        if runningCount == containerCount, containerCount > 0 { return .running }
        if runningCount == 0 { return .exited }
        return .partial
    }

    public var statusState: ProjectStatusState {
        if unhealthyCount > 0 { return .unhealthy }
        if runningCount == 0 { return .stopped }
        if runningCount < containerCount { return .needsAttention }
        if healthyCount > 0 { return .healthy }
        return .running
    }
}
