// CI/CIRunSummaryView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// A run at a glance like GitHub's summary: the job graph, then annotations and artifacts, scrolling together.
struct CIRunSummaryView: View {

    @Environment(CIRunDetailViewModel.self) private var viewModel

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: GitMetrics.Spacing.md) {
                if let error = viewModel.graphError {
                    GitBanner(symbol: "exclamationmark.triangle",
                           message: "Couldn\u{2019}t read the workflow file, so jobs aren\u{2019}t linked: \(error)",
                           onDismiss: viewModel.dismissGraphError)
                }
                CIGraphView()
                if !viewModel.annotations.isEmpty { CIAnnotationsView() }
                if viewModel.artifactsError != nil || !viewModel.artifacts.isEmpty { CIArtifactsView() }
            }
            .padding(GitMetrics.Spacing.md)
        }
    }
}

extension View {
    /// A summary section: inset from the panel like GitHub's darker cards.
    func summarySection() -> some View {
        modifier(CISummarySection())
    }
}

private struct CISummarySection: ViewModifier {
    @Environment(\.gitStyle) private var style

    func body(content: Content) -> some View {
        content
            .background(style.background, in: RoundedRectangle(cornerRadius: GitMetrics.Radius.tile, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: GitMetrics.Radius.tile, style: .continuous).strokeBorder(style.border, lineWidth: 0.5))
            .clipShape(RoundedRectangle(cornerRadius: GitMetrics.Radius.tile, style: .continuous))
    }
}

/// A section's title and its one-line description.
struct CISummaryHeader: View {
    @Environment(\.gitStyle) private var style
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(style.sectionLabel)
                .foregroundStyle(style.textPrimary)
            Text(subtitle)
                .font(style.font(11))
                .foregroundStyle(style.textSecondary)
        }
    }
}

#Preview {
    let vm = CIRunDetailViewModel(repository: MockGitRepository())
    return CIRunSummaryView()
        .environment(vm)
        .frame(width: 760, height: 640)
        .gitPanel()
        .padding()
        .background(GitUIStyle.system.background)
        .task { await vm.show(MockData.ciRuns[3]) }
}
#endif
