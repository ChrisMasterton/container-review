import Foundation

/// The last visible outcome is retained while a new request runs, including an old error.
enum LoadSnapshot<Value> {
    case unloaded
    case value(Value)
    case failure(String)

    init(_ result: Result<Value, any Error>) {
        switch result {
        case let .success(value): self = .value(value)
        case let .failure(error): self = .failure(error.localizedDescription)
        }
    }

    var value: Value? {
        guard case let .value(value) = self else { return nil }
        return value
    }

    var error: String? {
        guard case let .failure(message) = self else { return nil }
        return message
    }
}

enum LoadState<Value> {
    case settled(LoadSnapshot<Value>)
    case loading(previous: LoadSnapshot<Value>)

    var snapshot: LoadSnapshot<Value> {
        switch self {
        case let .settled(snapshot), let .loading(snapshot): snapshot
        }
    }

    var isLoading: Bool {
        if case .loading = self { return true }
        return false
    }

    @discardableResult
    mutating func begin() -> Bool {
        guard case let .settled(snapshot) = self else { return false }
        self = .loading(previous: snapshot)
        return true
    }

    mutating func complete(_ result: Result<Value, any Error>) {
        guard isLoading else { return }
        self = .settled(LoadSnapshot(result))
    }
}

/// A request arriving during inspection queues one more pass and suppresses the old result.
enum DetailRefreshState {
    case idle(LoadSnapshot<ContainerDetail>)
    case loading(previous: LoadSnapshot<ContainerDetail>)
    case reloadPending(previous: LoadSnapshot<ContainerDetail>)

    var snapshot: LoadSnapshot<ContainerDetail> {
        switch self {
        case let .idle(snapshot), let .loading(snapshot), let .reloadPending(snapshot): snapshot
        }
    }

    var isLoading: Bool {
        if case .idle = self { return false }
        return true
    }

    /// Only the caller that leaves idle owns the asynchronous work.
    mutating func request() -> Bool {
        switch self {
        case let .idle(snapshot):
            self = .loading(previous: snapshot)
            return true
        case let .loading(snapshot):
            self = .reloadPending(previous: snapshot)
            return false
        case .reloadPending:
            return false
        }
    }

    mutating func complete(_ result: Result<ContainerDetail, any Error>) {
        switch self {
        case let .reloadPending(snapshot): self = .loading(previous: snapshot)
        case .loading: self = .idle(LoadSnapshot(result))
        case .idle: break
        }
    }
}

/// Same-tail requests are ignored; a changed tail is retried before publishing a result.
enum LogRefreshState {
    case idle(LoadSnapshot<String>)
    case loading(tail: Int, previous: LoadSnapshot<String>)

    var snapshot: LoadSnapshot<String> {
        switch self {
        case let .idle(snapshot), let .loading(_, snapshot): snapshot
        }
    }

    var requestedTail: Int? {
        guard case let .loading(tail, _) = self else { return nil }
        return tail
    }

    var isLoading: Bool { requestedTail != nil }

    mutating func request(tail: Int) -> Bool {
        guard case let .idle(snapshot) = self else { return false }
        self = .loading(tail: tail, previous: snapshot)
        return true
    }

    mutating func complete(_ result: Result<String, any Error>, currentTail: Int) {
        guard case let .loading(tail, snapshot) = self else { return }
        self = tail == currentTail
            ? .idle(LoadSnapshot(result))
            : .loading(tail: currentTail, previous: snapshot)
    }
}
