import ContainerReviewCore
import Foundation

/// All projections belong to a single successful docker ps response.
struct ContainerInventory: Sendable {
    let containers: [ContainerSummary]
    let projects: [ComposeProjectSnapshot]
    let containersByID: [String: ContainerSummary]
    let projectsByID: [String: ComposeProjectSnapshot]
    let sortedContainers: [ContainerSortOrder: [ContainerSummary]]

    init(_ containers: [ContainerSummary]) {
        self.containers = containers
        projects = ComposeProjectGrouping.group(containers.map(\.projectSnapshot))
        containersByID = Dictionary(containers.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        projectsByID = Dictionary(projects.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        sortedContainers = Dictionary(uniqueKeysWithValues: ContainerSortOrder.allCases.map {
            ($0, Self.sorted(containers, by: $0))
        })
    }

    private static func sorted(_ values: [ContainerSummary], by sortOrder: ContainerSortOrder) -> [ContainerSummary] {
        values.sorted { lhs, rhs in
            switch sortOrder {
            case .name:
                compare(lhs.displayName, rhs.displayName)
            case .project:
                compare(lhs.projectServiceText, rhs.projectServiceText) || (
                    lhs.projectServiceText == rhs.projectServiceText &&
                    compare(lhs.displayName, rhs.displayName)
                )
            case .image:
                compare(lhs.image, rhs.image) || (
                    lhs.image == rhs.image &&
                    compare(lhs.displayName, rhs.displayName)
                )
            }
        }
    }

    private static func compare(_ lhs: String, _ rhs: String) -> Bool {
        lhs.localizedStandardCompare(rhs) == .orderedAscending
    }
}
