// CI/GitCIWorkflowFileView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// A workflow's definition file, read-only with line numbers, under its path and the commit it was read at.
public struct GitCIWorkflowFileView: View {
    @Environment(\.gitStyle) private var style
    private let file: CIWorkflowFile
    private let onRetry: (() -> Void)?

    /// - Parameter onRetry: Offered when the file couldn't be read; nil offers no retry.
    public init(file: CIWorkflowFile, onRetry: (() -> Void)? = nil) {
        self.file = file
        self.onRetry = onRetry
    }

    public var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(style.border).frame(height: 0.5)
            content
        }
    }

    private var header: some View {
        HStack(spacing: GitMetrics.Spacing.sm) {
            Image(systemName: "doc.text").foregroundStyle(style.textSecondary)
            Text(file.path)
                .font(style.monoCaption)
                .foregroundStyle(style.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Text(String(file.ref.prefix(7)))
                .font(style.monoCaption)
                .foregroundStyle(style.accent)
                .help(file.ref)
            Spacer(minLength: GitMetrics.Spacing.sm)
            if case .loaded(let text) = file.content {
                HistoryCopyButton(value: { text }, help: "Copy File", confirmation: "Copied File")
            }
        }
        .padding(.horizontal, GitMetrics.Spacing.md)
        .frame(height: 40)
    }

    @ViewBuilder
    private var content: some View {
        switch file.content {
        case .loading:
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            VStack {
                Group {
                    if let onRetry {
                        GitBanner(symbol: "exclamationmark.triangle", message: "Couldn\u{2019}t read the workflow file: \(message)",
                                  actionTitle: "Try Again", action: onRetry)
                    } else {
                        GitBanner(symbol: "exclamationmark.triangle", message: "Couldn\u{2019}t read the workflow file: \(message)")
                    }
                }
                .padding(GitMetrics.Spacing.sm)
                Spacer()
            }
        case .loaded(let text):
            CIWorkflowFileLines(lines: Self.lines(text))
        }
    }

    static func lines(_ text: String) -> [String] {
        var lines = text.components(separatedBy: "\n")
        if lines.count > 1, lines.last == "" { lines.removeLast() }
        return lines
    }
}

private struct CIWorkflowFileLines: View {
    @Environment(\.gitStyle) private var style
    let lines: [String]

    var body: some View {
        // A two-axis scroll view centres content smaller than itself; filling it from the top-left keeps a short file at the top.
        GeometryReader { geo in
            ScrollView([.vertical, .horizontal]) {
                lineStack
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height, alignment: .topLeading)
            }
        }
    }

    private var lineStack: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                HStack(alignment: .firstTextBaseline, spacing: GitMetrics.Spacing.md) {
                    Text(verbatim: "\(index + 1)")
                        .foregroundStyle(style.textSecondary.opacity(0.7))
                        .frame(width: 36, alignment: .trailing)
                    Text(verbatim: line.isEmpty ? " " : line)
                        .foregroundStyle(style.textPrimary)
                        .fixedSize()
                }
                .padding(.vertical, 1)
            }
        }
        .font(style.monoBody)
        .textSelection(.enabled)
        .padding(.vertical, GitMetrics.Spacing.sm)
        .padding(.trailing, GitMetrics.Spacing.lg)
    }
}

/// The kit's own presentation of `CIRunDetailViewModel.workflowFile`, for a host without `openWorkflowFile`.
struct CIWorkflowFileSheet: View {
    @Environment(\.gitStyle) private var style
    let file: CIWorkflowFile
    let onRetry: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            GitCIWorkflowFileView(file: file, onRetry: onRetry)
            Rectangle().fill(style.border).frame(height: 0.5)
            HStack {
                Spacer()
                Button("Done", action: onClose).keyboardShortcut(.defaultAction)
            }
            .padding(GitMetrics.Spacing.md)
        }
        .frame(minWidth: 640, idealWidth: 760, minHeight: 420, idealHeight: 620)
        .background(style.surface)
    }
}

#Preview {
    GitCIWorkflowFileView(file: CIWorkflowFile(path: ".github/workflows/ci.yml", ref: "8d95099c1a",
                                               content: .loaded("name: CI\non: push\njobs:\n  build:\n    runs-on: macos-15\n    steps:\n      - run: swift test\n")))
        .frame(width: 640, height: 420)
        .gitPanel()
        .padding()
        .background(GitUIStyle.system.background)
}

#Preview("Short file, tall pane") {
    GitCIWorkflowFileView(file: CIWorkflowFile(path: ".github/workflows/lint.yml", ref: "8d95099c1a",
                                               content: .loaded("on: push\njobs:\n  lint:\n    runs-on: macos-15\n")))
        .frame(width: 640, height: 900)
        .gitPanel()
        .padding()
        .background(GitUIStyle.system.background)
}
#endif
