// CI/CIStatusStyle.swift
// GroveUIKit
//
// How a run, job or step status looks everywhere it shows.

#if os(macOS)
import GroveKit
import SwiftUI

extension CIRunStatus {
    var symbol: String {
        switch self {
        case .queued: "clock.fill"
        case .inProgress: "arrow.triangle.2.circlepath.circle.fill"
        case .success: "checkmark.circle.fill"
        case .failure: "xmark.circle.fill"
        case .cancelled: "slash.circle.fill"
        case .skipped: "arrow.uturn.right.circle"
        case .neutral: "minus.circle"
        }
    }

    func color(in style: GitUIStyle) -> Color {
        switch self {
        case .queued, .inProgress: style.warning
        case .success: style.success
        case .failure: style.danger
        case .cancelled, .skipped, .neutral: style.textSecondary
        }
    }

    var badgeTone: GitStatusBadge.Tone {
        switch self {
        case .queued, .inProgress: .caution
        case .success: .positive
        case .failure: .negative
        case .cancelled, .skipped, .neutral: .neutral
        }
    }
}

/// The status symbol in its color; pulses while the run is going.
public struct GitCIStatusIcon: View {
    @Environment(\.gitStyle) private var style
    private let status: CIRunStatus
    private let size: CGFloat

    public init(status: CIRunStatus, size: CGFloat = 13) {
        self.status = status
        self.size = size
    }

    public var body: some View {
        Image(systemName: status.symbol)
            .font(style.font(size, .semibold))
            .foregroundStyle(status.color(in: style))
            .symbolEffect(.pulse, isActive: status == .inProgress)
            .accessibilityLabel(status.title)
    }
}

#Preview {
    VStack(alignment: .leading, spacing: GitMetrics.Spacing.sm) {
        ForEach(CIRunStatus.allCases, id: \.self) { status in
            HStack {
                GitCIStatusIcon(status: status)
                Text(status.title)
                Spacer()
                GitStatusBadge(title: status.title, symbol: status.symbol, tone: status.badgeTone)
            }
        }
    }
    .frame(width: 260)
    .padding()
    .background(GitUIStyle.system.surface)
}
#endif
