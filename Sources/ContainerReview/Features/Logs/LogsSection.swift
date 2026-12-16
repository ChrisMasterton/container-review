import AppKit
import ContainerReviewCore
import SwiftUI

struct LogsSection: View {
    @ObservedObject var inspection: ContainerInspection
    let containerState: String

    var body: some View {
        let followRequest = inspection.logFollowRequest(containerState: containerState)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Logs")
                        .font(.headline)
                    Text(inspection.followLogs ? "Following logs" : "Follow is off")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Toggle("Follow", isOn: $inspection.followLogs)
                    .toggleStyle(.switch)
                    .frame(width: 92, alignment: .trailing)
                Stepper("Tail \(inspection.tailLines)", value: $inspection.tailLines, in: 50...2000, step: 50)
                    .frame(width: 112)
                Button { Task { await inspection.refreshLogs() } } label: {
                    Label("Refresh Logs", systemImage: "arrow.clockwise")
                }
                .disabled(inspection.isLoadingLogs)
            }

            ScrollView([.vertical, .horizontal]) {
                Text(inspection.logsError ?? (inspection.logs.isEmpty ? "No log output returned for the selected tail." : inspection.logs))
                    .foregroundStyle(Color(nsColor: NSColor(calibratedWhite: 0.84, alpha: 1)))
                    .font(.system(size: 12, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
            .frame(minHeight: 260)
            .background(Color(nsColor: NSColor(calibratedWhite: 0.055, alpha: 1)))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.65), lineWidth: 1)
            }

            HStack {
                Text("Bounded log tail")
                Spacer()
                if inspection.isLoadingLogs {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .task(id: followRequest) {
            if let followRequest { await inspection.follow(followRequest) }
        }
        .task(id: inspection.tailLines) {
            if !inspection.followLogs { await inspection.refreshLogs() }
        }
    }
}
