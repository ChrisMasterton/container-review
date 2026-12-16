import AppKit
import ContainerReviewCore
import SwiftUI

struct ResourceSections: View {
    let detail: ContainerDetail

    var body: some View {
        Grid(alignment: .topLeading, horizontalSpacing: 22, verticalSpacing: 12) {
            GridRow {
                DetailSection(title: "Ports") {
                    if detail.ports.isEmpty {
                        EmptySectionText("No published ports")
                    } else {
                        ForEach(detail.ports) { port in
                            ResourceLine(
                                leading: port.containerPort,
                                trailing: "\(port.displayHost):\(port.hostPort)",
                                symbol: port.url == nil ? "circle" : "circle.fill",
                                color: port.url == nil ? .secondary : .green
                            )
                        }
                    }
                }

                DetailSection(title: "Mounts") {
                    if detail.mounts.isEmpty {
                        EmptySectionText("No mounts")
                    } else {
                        ForEach(detail.mounts) { mount in
                            ResourceLine(
                                leading: mount.destination,
                                trailing: mount.source,
                                symbol: "externaldrive",
                                color: .blue
                            )
                        }
                    }
                }

                DetailSection(title: "Networks") {
                    if detail.networks.isEmpty {
                        EmptySectionText("No networks")
                    } else {
                        ForEach(detail.networks) { network in
                            ResourceLine(
                                leading: network.name,
                                trailing: network.ipAddress,
                                symbol: "point.3.connected.trianglepath.dotted",
                                color: .purple
                            )
                        }
                    }
                }
            }
        }
    }
}
