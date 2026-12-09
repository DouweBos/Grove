// CI/CIRunDetailView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// Detail card for the selected run: what ran, where, how it went, and its jobs.
struct CIRunDetailView: View {
    @Environment(\.gitStyle) private var style
    @Environment(\.ciHost) private var host
    @Environment(\.openURL) private var openURL
    @Environment(CIViewModel.self) private var viewModel

    var body: some View {
        Group {
            if let run = viewModel.selectedRun {
                VStack(spacing: 0) {
                    header(run)
                    Rectangle().fill(style.border).frame(height: 0.5)
                    CIJobsView()
                }
            } else {
                GitEmptyState(systemImage: "play.circle", title: "No Run Selected",
                               subtitle: "Select a workflow run to see its jobs.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .gitPanel()
    }

    // MARK: - Header

    private func header(_ run: CIRun) -> some View {
        summaryRow(run)
            .padding(GitMetrics.Spacing.lg)
    }

    private func summaryRow(_ run: CIRun) -> some View {
        HStack(alignment: .top, spacing: GitMetrics.Spacing.md) {
            VStack(alignment: .leading, spacing: GitMetrics.Spacing.xs) {
                Text(run.title)
                    .font(style.font(17, .semibold))
                    .foregroundStyle(style.textPrimary)
                    .textSelection(.enabled)
                HStack(spacing: GitMetrics.Spacing.sm) {
                    GitStatusBadge(title: run.status.title, symbol: run.status.symbol, tone: run.status.badgeTone).fixedSize()
                    Text(summary(run))
                        .font(style.monoCaption)
                        .foregroundStyle(style.textSecondary)
                        .lineLimit(1)
                }
                HStack(spacing: GitMetrics.Spacing.xs) {
                    if let branch = run.branch { GitBranchLabel(name: branch, kind: .remoteBranch) }
                    Text(run.shortSHA).font(style.monoCaption).foregroundStyle(style.accent)
                    HistoryCopyButton(value: { run.headSHA }, help: "Copy SHA", confirmation: "Copied SHA")
                }
            }
            Spacer(minLength: GitMetrics.Spacing.md)
            HStack(spacing: GitMetrics.Spacing.sm) {
                Button { CIOpenRunAction(host: host, openURL: openURL)(run) } label: { Image(systemName: "safari") }
                    .help("Open on \(viewModel.serviceName)")
                if run.status.isActive {
                    if viewModel.canNotify {
                        let isWatching = viewModel.isWatching(run)
                        Button { viewModel.toggleNotification(for: run) } label: { Image(systemName: isWatching ? "bell.fill" : "bell") }
                            .help(isWatching ? "Stop Notifying" : "Notify When Finished")
                    }
                    Button("Cancel Run", role: .destructive) { viewModel.request(.cancel, on: run) }
                } else {
                    Menu("Re-run") { CIRunActions(run: run) }
                        .fixedSize()
                }
            }
            .disabled(viewModel.isPerforming)
        }
    }

    /// `CI #12 · attempt 2 · push by jane · 3m 07s`
    private func summary(_ run: CIRun) -> String {
        var parts = ["\(run.workflowName) #\(run.number)"]
        if run.attempt > 1 { parts.append("attempt \(run.attempt)") }
        parts.append(run.actor.isEmpty ? run.event : "\(run.event) by \(run.actor)")
        if let duration = run.duration() { parts.append(CIDuration.text(duration)) }
        return parts.joined(separator: " \u{00B7} ")
    }
}

/// Re-run and cancel items for a run, shared by the detail header and the list's context menu.
struct CIRunActions: View {
    @Environment(CIViewModel.self) private var viewModel
    let run: CIRun

    var body: some View {
        if run.status.isActive {
            if !viewModel.canNotify {
                EmptyView()
            } else if viewModel.isWatching(run) {
                Button("Stop Notifying", systemImage: "bell.slash") { viewModel.toggleNotification(for: run) }
            } else {
                Button("Notify When Finished", systemImage: "bell") { viewModel.toggleNotification(for: run) }
            }
            Button("Cancel Run", systemImage: "xmark.circle", role: .destructive) { viewModel.request(.cancel, on: run) }
        } else {
            Button("Re-run All Jobs", systemImage: "arrow.clockwise") { viewModel.request(.rerun, on: run) }
            Button("Re-run Failed Jobs", systemImage: "arrow.clockwise.circle") { viewModel.request(.rerunFailed, on: run) }
                .disabled(!viewModel.canRerunFailed(run))
        }
    }
}

#Preview {
    let vm = CIViewModel(repository: MockGitRepository(), watcher: CIRunWatcher(notifier: PreviewCINotifier()))
    return CIRunDetailView()
        .environment(vm)
        .environment(vm.detail)
        .frame(width: 620, height: 480)
        .padding()
        .background(GitUIStyle.system.background)
        .task { await vm.refresh() }
}
#endif
