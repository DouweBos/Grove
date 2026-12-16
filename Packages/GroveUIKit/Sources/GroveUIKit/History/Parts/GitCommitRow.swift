// History/Parts/GitCommitRow.swift
// GroveUIKit
//
// One commit as History lists it, for a short list elsewhere such as a stack's layer.

#if os(macOS)
import GroveKit
import SwiftUI

public struct GitCommitRow<Accessory: View>: View {
    @Environment(\.gitStyle) private var style
    private let commit: CommitInfo
    private let avatarURL: URL?
    private let accessory: Accessory

    /// - Parameters:
    ///   - avatarURL: The author's picture when the app knows it, e.g. from a forge; nil asks the history host.
    ///   - accessory: Trails the row, e.g. the commit's checks.
    public init(commit: CommitInfo, avatarURL: URL? = nil, @ViewBuilder accessory: () -> Accessory) {
        self.commit = commit
        self.avatarURL = avatarURL
        self.accessory = accessory()
    }

    public var body: some View {
        HStack(spacing: GitMetrics.Spacing.sm) {
            CommitAvatar(name: commit.authorName, email: commit.authorEmail, size: .medium, url: avatarURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(commit.summary)
                    .font(style.font(13, .medium))
                    .foregroundStyle(style.textPrimary)
                    .lineLimit(1)
                HStack(spacing: GitMetrics.Spacing.xs) {
                    Text("\(commit.shortSHA) · \(commit.authorName) · \(commit.authorDate.commitRelative())").lineLimit(1)
                    if commit.isMerge { Image(systemName: "arrow.triangle.merge").accessibilityLabel("Merge commit") }
                }
                .font(style.monoCaption)
                .foregroundStyle(style.textSecondary)
            }
            Spacer(minLength: 0)
            accessory
        }
        .padding(.horizontal, GitMetrics.Spacing.md)
        .frame(height: 46 * style.fontScale)
        .contentShape(Rectangle())
    }
}
extension GitCommitRow where Accessory == EmptyView {
    public init(commit: CommitInfo, avatarURL: URL? = nil) {
        self.init(commit: commit, avatarURL: avatarURL) { EmptyView() }
    }
}
#endif
