import AppKit
import ContainerReviewCore
import SwiftUI

enum ContainerSortOrder: String, CaseIterable, Identifiable {
    case name
    case project
    case image

    var id: Self { self }

    var label: String {
        switch self {
        case .name: "Name"
        case .project: "Project"
        case .image: "Image"
        }
    }
}

enum ContainerScope: String, CaseIterable, Identifiable {
    case running
    case all

    var id: Self { self }

    var label: String {
        switch self {
        case .running: "Running"
        case .all: "All"
        }
    }
}

enum ReviewMode: String, CaseIterable, Identifiable {
    case projects
    case containers
    case ports

    var id: Self { self }

    var label: String {
        switch self {
        case .projects: "Projects"
        case .containers: "Containers"
        case .ports: "Ports"
        }
    }

    var systemImage: String {
        switch self {
        case .projects: "square.grid.2x2"
        case .containers: "shippingbox"
        case .ports: "network"
        }
    }
}
