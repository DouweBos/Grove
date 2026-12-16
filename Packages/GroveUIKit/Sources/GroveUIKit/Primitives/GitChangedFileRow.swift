// Primitives/GitChangedFileRow.swift
// GroveUIKit
//
// One changed file in a list beside its diff: name, dimmed directory, line counts and status.

#if os(macOS)
import GroveKit
import SwiftUI

public struct GitChangedFileRow<Icon: View, Accessory: View>: View {
    @Environment(\.gitStyle) private var style
    private let file: FileDiff
    private let icon: Icon
    private let accessory: Accessory

    /// - Parameters:
    ///   - icon: Leads the row, e.g. the app's file-type icon.
    ///   - accessory: Sits before the counts, e.g. a reviewed mark.
    public init(file: FileDiff, @ViewBuilder icon: () -> Icon, @ViewBuilder accessory: () -> Accessory) {
        self.file = file
        self.icon = icon()
        self.accessory = accessory()
    }

    public var body: some View {
        let path = file.path as NSString
        HStack(spacing: 6) {
            icon
            Text(path.lastPathComponent).foregroundStyle(style.textPrimary).lineLimit(1)
            Text(path.deletingLastPathComponent)
                .foregroundStyle(style.textSecondary)
                .lineLimit(1)
                .truncationMode(.head)
            Spacer(minLength: GitMetrics.Spacing.xs)
            accessory
            GitDiffStatsLabel(stats: file.stats)
            GitFileStatusBadge(status: file.status)
        }
        .font(style.font(12))
    }
}

extension GitChangedFileRow where Icon == EmptyView, Accessory == EmptyView {
    public init(file: FileDiff) {
        self.init(file: file, icon: { EmptyView() }, accessory: { EmptyView() })
    }
}

extension GitChangedFileRow where Accessory == EmptyView {
    public init(file: FileDiff, @ViewBuilder icon: () -> Icon) {
        self.init(file: file, icon: icon, accessory: { EmptyView() })
    }
}
#endif
