// CI/CIRunRow.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// One workflow run in a list: status, title, then workflow, branch and age, or running time while it runs.
public struct GitCIRunRow: View {
    @Environment(\.gitStyle) private var style
    private let run: CIRun
    private let isWatched: Bool

    /// - Parameter isWatched: A notification is due when it finishes.
    public init(run: CIRun, isWatched: Bool = false) {
        self.run = run
        self.isWatched = isWatched
    }

    public var body: some View {
        HStack(alignment: .top, spacing: GitMetrics.Spacing.sm) {
            GitCIStatusIcon(status: run.status)
                .frame(width: 16)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 3) {
                Text(run.title)
                    .font(style.rowTitle)
                    .foregroundStyle(style.textPrimary)
                    .lineLimit(2)
                HStack(spacing: GitMetrics.Spacing.sm) {
                    Text(verbatim: "\(run.workflowName) #\(run.number)").lineLimit(1)
                    if let branch = run.branch {
                        Text(branch).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    if isWatched {
                        Image(systemName: "bell.fill").help("Notifies when finished")
                    }
                    if run.status.isActive, let start = run.startedDate {
                        CIElapsedText(start: start, end: nil, isActive: true)
                    } else {
                        Text(run.createdDate, format: .relative(presentation: .named)).lineLimit(1).fixedSize()
                    }
                }
                .font(style.monoCaption)
                .foregroundStyle(style.textSecondary)
            }
        }
    }
}

#Preview {
    VStack(spacing: 2) {
        ForEach(MockData.ciRuns) { GitCIRunRow(run: $0).gitSelectableRow(isSelected: $0.id == 146) }
    }
    .padding(GitMetrics.Spacing.sm)
    .frame(width: 360)
    .gitPanel()
    .padding()
    .background(GitUIStyle.system.background)
}
#endif
