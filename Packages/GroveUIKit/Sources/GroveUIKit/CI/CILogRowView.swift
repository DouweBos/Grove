// CI/CILogRowView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// A step's header in the log: opens and closes the step's lines.
struct CILogStepHeader: View {
    @Environment(\.gitStyle) private var style
    let section: CILogSection
    let isExpanded: Bool
    let onToggle: () -> Void

    @Environment(\.logViewportWidth) private var viewportWidth
    @Environment(\.logScrollOffset) private var scrollOffset

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: GitMetrics.Spacing.sm) {
                Image(systemName: "chevron.right")
                    .font(style.font(10, .semibold))
                    .foregroundStyle(style.textSecondary)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .opacity(section.lines.isEmpty ? 0 : 1)
                    .frame(width: 12)
                if let step = section.step {
                    CIStepRow(step: step)
                } else {
                    Text(section.title).font(style.rowTitle)
                    Spacer(minLength: 0)
                }
            }
            .padding(.leading, GitMetrics.Spacing.md)
            // Clear of a legacy scroll bar, which covers the viewport's edge.
            .padding(.trailing, GitMetrics.Spacing.xl)
            // Spans the visible width and follows horizontal scrolling, like a diff's hunk header.
            .frame(width: viewportWidth, height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(x: scrollOffset)
        .accessibilityLabel("\(section.title), \(section.step?.status.title ?? "")")
    }
}

/// One log line: its number, then the text in its terminal colors, tinted for errors and warnings; group headers fold their lines.
struct CILogRowView: View {
    @Environment(\.gitStyle) private var style
    let line: CILogLine
    var isGroupExpanded = false
    var searchText = ""
    var isCurrentMatch = false
    var onToggleGroup: () -> Void = {}

    @Environment(\.logViewportWidth) private var viewportWidth
    @Environment(\.logScrollOffset) private var scrollOffset

    static let numberWidth: CGFloat = 44
    static let gutterWidth = numberWidth + GitMetrics.Spacing.md + 14

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(verbatim: "\(line.number)")
                    .foregroundStyle(style.textSecondary.opacity(0.7))
                    .frame(width: Self.numberWidth, alignment: .trailing)
                    .padding(.trailing, GitMetrics.Spacing.md)
                Image(systemName: "chevron.right")
                    .font(style.font(9, .semibold))
                    .foregroundStyle(style.textSecondary)
                    .rotationEffect(.degrees(isGroupExpanded ? 90 : 0))
                    .opacity(line.kind == .group ? 1 : 0)
                    .frame(width: 14, alignment: .leading)
            }
            // Pinned while the text scrolls sideways underneath.
            .padding(.vertical, 1)
            .background(fill)
            .background(style.surface)
            .offset(x: scrollOffset)
            .zIndex(1)
            Text(CILogText.attributed(line.text, searchText: searchText, style: style))
                .foregroundStyle(textColor)
                .fontWeight(line.kind == .group ? .semibold : .regular)
                .textSelection(.enabled)
                .fixedSize(horizontal: viewportWidth != nil, vertical: false)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, GitMetrics.Spacing.lg)
                .padding(.leading, line.group == nil ? 0 : GitMetrics.Spacing.md)
                .padding(.vertical, 1)
        }
        .font(style.monoBody)
        .background(fill)
        .contentShape(Rectangle())
        .onTapGesture { if line.kind == .group { onToggleGroup() } }
    }

    private var textColor: Color {
        switch line.kind {
        case .error: style.danger
        case .warning: style.warning
        case .notice: style.info
        case .command: style.info
        case .debug: style.textSecondary
        case .plain, .group: style.textPrimary
        }
    }

    private var fill: Color {
        if isCurrentMatch { return style.selectionFill }
        switch line.kind {
        case .error: return style.dangerFill
        case .warning: return style.warningFill
        default: return .clear
        }
    }
}

/// A log line's text with its terminal styles, and search matches marked.
enum CILogText {

    static func attributed(_ text: String, searchText: String = "", style: GitUIStyle) -> AttributedString {
        var result = AttributedString()
        for span in ANSIParser.spans(text) {
            var run = AttributedString(span.text)
            if let color = span.color { run.foregroundColor = color.color(in: style) }
            if span.isBold || span.isItalic {
                let weighted = style.monoBody.weight(span.isBold ? .bold : .regular)
                run.font = span.isItalic ? weighted.italic() : weighted
            }
            if span.isUnderlined { run.underlineStyle = .single }
            result += run
        }
        guard !searchText.isEmpty else { return result }
        var searched = result.startIndex..<result.endIndex
        while let match = result[searched].range(of: searchText, options: .caseInsensitive) {
            result[match].backgroundColor = style.searchMatchFill
            searched = match.upperBound..<result.endIndex
        }
        return result
    }
}

extension ANSIColor {
    /// Terminal colors in the app's palette; black and white follow the appearance so neither disappears.
    func color(in style: GitUIStyle) -> Color {
        switch self {
        case .black: style.textSecondary
        case .red: style.danger
        case .green: style.success
        case .yellow: style.warning
        case .blue: style.info
        case .magenta: style.ansiMagenta
        case .cyan: style.ansiCyan
        case .white: style.textPrimary
        }
    }
}

#Preview {
    VStack(alignment: .leading, spacing: 0) {
        CILogRowView(line: CILogLine(id: 9, number: 0, text: "\u{1B}[32m✔\u{1B}[0m \u{1B}[1mDiffParserTests\u{1B}[0m \u{1B}[36mpassed\u{1B}[0m",
                                     kind: .plain, group: nil), searchText: "parser")
        CILogRowView(line: CILogLine(id: 0, number: 1, text: "Run swift test", kind: .group, group: nil), isGroupExpanded: true)
        CILogRowView(line: CILogLine(id: 1, number: 2, text: "shell: /bin/bash -e {0}", kind: .plain, group: 0))
        CILogRowView(line: CILogLine(id: 2, number: 3, text: "Compiling GroveApp.swift", kind: .plain, group: nil))
        CILogRowView(line: CILogLine(id: 3, number: 4, text: "Variable was never mutated", kind: .warning, group: nil))
        CILogRowView(line: CILogLine(id: 4, number: 5, text: "Process completed with exit code 65.", kind: .error, group: nil))
    }
    .frame(width: 520)
    .padding(.vertical)
    .background(GitUIStyle.system.surface)
}
#endif
