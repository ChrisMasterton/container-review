import ContainerReviewCore
import Foundation

/// Derived from the authoritative load/filter states; it never owns another copy of the data.
enum ListPresentationState: Equatable {
    case content
    case loading
    case failure(String)
    case empty
    case noMatches

    init(error: String?, isRefreshing: Bool, isEmpty: Bool, hasMatches: Bool) {
        if let error { self = .failure(error) }
        else if isRefreshing && isEmpty { self = .loading }
        else if hasMatches { self = .content }
        else { self = isEmpty ? .empty : .noMatches }
    }
}

enum SystemWarningState {
    case none
    case uptime(SystemWarning)
    case portPressure(SystemWarning)

    init(mode: ReviewMode, uptime: TimeInterval, pressure: SocketPressure?, now: Date) {
        if mode == .ports, let warning = pressure?.warning { self = .portPressure(warning) }
        else if let warning = UptimeWarning.warning(uptime: uptime, now: now) { self = .uptime(warning) }
        else { self = .none }
    }

    var warning: SystemWarning? {
        switch self {
        case .none: nil
        case let .uptime(warning), let .portPressure(warning): warning
        }
    }
}
