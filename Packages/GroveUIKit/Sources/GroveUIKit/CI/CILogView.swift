// CI/CILogView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// The selected job's steps, each opening to its log lines.
struct CILogView: View {
    @Environment(\.gitStyle) private var style

    @Environment(\.ciHost) private var host
    @Environment(CILogViewModel.self) private var viewModel
    @State private var ownWrap = false
    /// Shows a back button to the run's summary when set.
    var onBack: (() -> Void)?

    private var wrapLines: Binding<Bool> { host.diffOptions?.wrapsLines ?? $ownWrap }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(style.border).frame(height: 0.5)
            content
        }
    }

    private var header: some View {
        HStack(spacing: GitMetrics.Spacing.sm) {
            if let onBack {
                Button(action: onBack) { Label("Summary", systemImage: "chevron.left") }
                    .help("Back to the Run\u{2019}s Summary")
            }
            HStack(spacing: GitMetrics.Spacing.sm) {
                if let count = viewModel.document?.lineCount, count > 0 {
                    Text("\(count) lines").font(style.monoCaption).foregroundStyle(style.textSecondary).fixedSize()
                }
                Spacer(minLength: GitMetrics.Spacing.sm)
                if viewModel.isLoading { ProgressView().controlSize(.small) }
                search
                GitWrapLinesToggle(isOn: wrapLines)
                HistoryCopyButton(value: { viewModel.plainText }, help: "Copy Log", confirmation: "Copied Log")
            }
            .disabled(viewModel.document == nil)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, GitMetrics.Spacing.md)
        .frame(height: 40)
    }

    @ViewBuilder
    private var search: some View {
        GitSearchField(placeholder: "Search log", text: viewModel.searchText) { text in Task { await viewModel.setSearchText(text) } }
            .frame(minWidth: 110, maxWidth: 200)
            .onSubmit { viewModel.nextMatch() }
        if !viewModel.searchText.isEmpty {
            Text(viewModel.currentMatchIndex.map { "\($0 + 1)/\(viewModel.matches.count)" } ?? "0/0")
                .font(style.monoCaption)
                .foregroundStyle(style.textSecondary)
                .fixedSize()
            Button { viewModel.previousMatch() } label: { Image(systemName: "chevron.up") }
                .help("Previous Match")
            Button { viewModel.nextMatch() } label: { Image(systemName: "chevron.down") }
                .help("Next Match")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let error = viewModel.errorMessage, viewModel.document?.lineCount ?? 0 == 0 {
            VStack(spacing: 0) {
                GitBanner(symbol: "exclamationmark.triangle", message: "Couldn't load the log: \(error)", actionTitle: "Try Again",
                       action: { Task { await viewModel.reload() } }, onDismiss: viewModel.dismissError)
                    .padding(GitMetrics.Spacing.sm)
                rows
            }
        } else if viewModel.rows.isEmpty {
            if viewModel.isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GitEmptyState(systemImage: "text.alignleft",
                               title: viewModel.isWaitingForJob ? "Waiting for a Runner" : "No Log",
                               subtitle: viewModel.isWaitingForJob ? nil : "This job didn't produce any output.")
            }
        } else {
            VStack(spacing: 0) {
                if viewModel.isWaitingForJob {
                    GitBanner(symbol: "clock", message: "The log appears when the job finishes.")
                        .padding(GitMetrics.Spacing.sm)
                }
                rows
            }
        }
    }

    private var rows: some View {
        ScrollViewReader { proxy in
            CILogScrollView(wrapLines: wrapLines.wrappedValue) {
                CILogRows(rows: viewModel.rows, longestLine: viewModel.document?.longestLine ?? 0)
            }
            .onChange(of: viewModel.currentMatch) { _, match in
                // Leading, so a long line's start stays in view when lines don't wrap.
                if let match { proxy.scrollTo(match, anchor: UnitPoint(x: 0, y: 0.5)) }
            }
        }
    }
}

/// Lazy rows sized like a diff: as wide as the longest line, or the viewport when that's wider or lines wrap.
private struct CILogRows: View {
    @Environment(\.gitStyle) private var style
    @Environment(CILogViewModel.self) private var viewModel
    @Environment(\.logViewportWidth) private var viewportWidth
    let rows: [CILogRow]
    let longestLine: Int

    /// Advance of one character of `style.monoBody`.
    private static let characterWidth: CGFloat = 7.3

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(rows) { row in
                switch row {
                case .step(let section):
                    CILogStepHeader(section: section, isExpanded: viewModel.isExpanded(section)) { viewModel.toggleStep(section) }
                case .line(let line):
                    CILogRowView(line: line, isGroupExpanded: viewModel.expandedGroups.contains(line.id),
                                 searchText: viewModel.searchText, isCurrentMatch: viewModel.currentMatch == line.id) {
                        viewModel.toggleGroup(line)
                    }
                }
            }
        }
        .padding(.vertical, GitMetrics.Spacing.xs)
        .frame(width: viewportWidth.map { max($0, CILogRowView.gutterWidth + CGFloat(longestLine) * Self.characterWidth + 40) },
               alignment: .leading)
    }
}

#Preview {
    let vm = CILogViewModel(repository: MockGitRepository())
    return CILogView()
        .environment(vm)
        .frame(width: 640, height: 420)
        .gitPanel()
        .padding()
        .background(GitUIStyle.system.background)
        .task { await vm.show(MockData.ciJobs(for: MockData.ciRuns[3])[1]) }
}
#endif
