import ContainerReviewCore
import Foundation

enum SelectionState<ID: Hashable>: Equatable {
    case none
    case selected(ID)

    var id: ID? {
        guard case let .selected(id) = self else { return nil }
        return id
    }

    mutating func select(_ id: ID?) {
        self = id.map(Self.selected) ?? .none
    }

    mutating func reconcile(with availableIDs: some Sequence<ID>) {
        guard let id, !availableIDs.contains(id) else { return }
        self = .none
    }
}

enum ActionAlertState: Equatable {
    case dismissed
    case presented(String)

    var message: String? {
        guard case let .presented(message) = self else { return nil }
        return message
    }

    mutating func present(_ message: String) { self = .presented(message) }
    mutating func dismiss() { self = .dismissed }
}

enum ShellLaunchState: Equatable {
    case idle
    case opening(directory: URL)

    func canOpen(_ directory: URL?) -> Bool {
        if case .idle = self { return directory != nil }
        return false
    }

    mutating func request(directory: URL?) -> URL? {
        guard case .idle = self, let directory else { return nil }
        self = .opening(directory: directory)
        return directory
    }

    mutating func finish() { self = .idle }
}

enum LogFollowingState: Hashable {
    case off
    case following(UUID)

    var isEnabled: Bool { self != .off }

    mutating func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        self = enabled ? .following(UUID()) : .off
    }

    mutating func restart() {
        if isEnabled { self = .following(UUID()) }
    }
}

enum LogDisclosureState: Hashable {
    case collapsed
    case expanded

    var isExpanded: Bool { self == .expanded }
    mutating func setExpanded(_ expanded: Bool) { self = expanded ? .expanded : .collapsed }
}

enum ProjectEndpointResolution {
    enum Origin { case saved, legacy, automatic }

    case unavailable
    case needsChoice
    case resolved(ComposeProjectEndpoint, origin: Origin)

    var endpoint: ComposeProjectEndpoint? {
        guard case let .resolved(endpoint, _) = self else { return nil }
        return endpoint
    }
}

struct ProjectEndpointPreferences {
    private(set) var keys: [String: String]

    init(savedData: Data?) {
        keys = savedData.flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
    }

    func resolve(_ project: ComposeProjectSnapshot) -> ProjectEndpointResolution {
        let endpoints = project.endpoints.filter { $0.browserURL != nil }
        if let key = keys[project.id] {
            if let endpoint = endpoints.first(where: { $0.preferenceKey == key }) {
                return .resolved(endpoint, origin: .saved)
            }
            let legacyMatches = endpoints.filter { $0.legacyPreferenceKey == key }
            if legacyMatches.count == 1, let endpoint = legacyMatches.first {
                return .resolved(endpoint, origin: .legacy)
            }
        }
        if endpoints.count == 1, let endpoint = endpoints.first { return .resolved(endpoint, origin: .automatic) }
        return endpoints.isEmpty ? .unavailable : .needsChoice
    }

    mutating func choose(_ endpoint: ComposeProjectEndpoint, for project: ComposeProjectSnapshot) -> Bool {
        guard endpoint.browserURL != nil else { return false }
        keys[project.id] = endpoint.preferenceKey
        return true
    }

    var savedData: Data? { try? JSONEncoder().encode(keys) }
}
