// CI/CIArtifactsView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// Files the run uploaded, in a table under its graph like GitHub's summary; each downloads as a zip until it expires.
struct CIArtifactsView: View {
    @Environment(\.gitStyle) private var style
    @Environment(\.ciHost) private var host
    @Environment(CIRunDetailViewModel.self) private var viewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            CISummaryHeader(title: "Artifacts", subtitle: "Produced during runtime")
                .padding([.horizontal, .top], GitMetrics.Spacing.xl)
                .padding(.bottom, GitMetrics.Spacing.md)
            if let error = viewModel.artifactsError, viewModel.artifacts.isEmpty {
                GitBanner(symbol: "exclamationmark.triangle", message: "Couldn\u{2019}t load the artifacts: \(error)", actionTitle: "Try Again",
                       action: { Task { await viewModel.reload() } }, onDismiss: viewModel.dismissArtifactsError)
                .padding([.horizontal, .bottom], GitMetrics.Spacing.xl)
            } else {
                VStack(spacing: 0) {
                    CIArtifactColumns {
                        Text("Name")
                    } size: {
                        Text("Size")
                    } digest: {
                        Text("Digest")
                    } action: {
                        Color.clear.frame(height: 1)
                    }
                    .font(style.font(12, .medium))
                    .foregroundStyle(style.textSecondary)
                    .padding(.vertical, GitMetrics.Spacing.sm)
                    ForEach(viewModel.artifacts) { artifact in
                        Rectangle().fill(style.border).frame(height: 1)
                        CIArtifactRow(artifact: artifact, download: viewModel.downloads[artifact.id],
                                      onDownload: { download(artifact) },
                                      onReveal: { viewModel.savedLocation(of: artifact).map(host.reveal) })
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, GitMetrics.Spacing.xl)
                .padding(.bottom, GitMetrics.Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .summarySection()
    }

    private func download(_ artifact: CIArtifact) {
        Task { await viewModel.downloadArtifact(artifact, to: await host.chooseDestination(for: artifact)) }
    }
}

/// One row of the artifacts grid: name, size, digest, and the download or its outcome.
private struct CIArtifactRow: View {
    @Environment(\.gitStyle) private var style
    let artifact: CIArtifact
    var download: CIRunDetailViewModel.Download?
    let onDownload: () -> Void
    let onReveal: () -> Void

    var body: some View {
        CIArtifactColumns {
            HStack(spacing: GitMetrics.Spacing.sm) {
                Image(systemName: "shippingbox")
                    .font(style.font(13))
                    .foregroundStyle(style.textSecondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(artifact.name)
                        .font(style.rowTitle)
                        .foregroundStyle(artifact.isExpired ? style.textSecondary : style.textPrimary)
                        .lineLimit(2)
                        .textSelection(.enabled)
                    if case .failed(let message) = download {
                        Text("Download failed: \(message)")
                            .font(style.font(11))
                            .foregroundStyle(style.danger)
                            .lineLimit(2)
                    }
                }
            }
        } size: {
            Text(ByteCountFormatter.string(fromByteCount: Int64(artifact.sizeInBytes), countStyle: .file))
                .font(style.monoCaption)
                .foregroundStyle(style.textPrimary)
        } digest: {
            digest
        } action: {
            action
        }
        .padding(.vertical, GitMetrics.Spacing.md)
        .help(expiry)
    }

    @ViewBuilder private var digest: some View {
        if let digest = artifact.digest {
            HStack(spacing: GitMetrics.Spacing.xs) {
                Text(digest)
                    .font(style.monoCaption)
                    .foregroundStyle(style.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HistoryCopyButton(value: { digest }, help: "Copy Digest", confirmation: "Copied digest")
            }
        } else {
            Text("\u{2014}").font(style.monoCaption).foregroundStyle(style.textSecondary)
        }
    }

    private var expiry: String {
        if artifact.isExpired { return "Expired" }
        return artifact.expiresDate.map { "Expires \($0.formatted(.relative(presentation: .named)))" } ?? ""
    }

    @ViewBuilder private var action: some View {
        if artifact.isExpired {
            GitStatusBadge(title: "Expired", symbol: "clock.badge.xmark", tone: .neutral).fixedSize()
        } else {
            switch download {
            case .running:
                ProgressView().controlSize(.small)
            case .saved:
                Button { onReveal() } label: { Image(systemName: "folder") }
                    .buttonStyle(.borderless)
                    .help("Show in Finder")
            case .failed, nil:
                Button { onDownload() } label: { Image(systemName: "arrow.down.to.line") }
                    .buttonStyle(.borderless)
                    .help("Download \(artifact.name)")
            }
        }
    }
}

/// The table's columns, shared by its header and rows so they line up: the name takes what the others leave.
private struct CIArtifactColumns<Name: View, Size: View, Digest: View, Action: View>: View {
    @ViewBuilder let name: () -> Name
    @ViewBuilder let size: () -> Size
    @ViewBuilder let digest: () -> Digest
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(spacing: GitMetrics.Spacing.lg) {
            name().frame(maxWidth: .infinity, alignment: .leading)
            size().frame(width: 80, alignment: .leading)
            digest().frame(width: 280, alignment: .leading)
            action().frame(width: 88, alignment: .trailing)
        }
    }
}

#Preview {
    let vm = CIRunDetailViewModel(repository: MockGitRepository())
    return CIArtifactsView()
        .environment(vm)
        .frame(width: 760)
        .padding()
        .background(GitUIStyle.system.surface)
        .task { await vm.show(MockData.ciRuns[2]) }
}
#endif
