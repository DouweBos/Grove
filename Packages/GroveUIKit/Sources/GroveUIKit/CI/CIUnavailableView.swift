// CI/CIUnavailableView.swift
// GroveUIKit

#if os(macOS)
import GroveKit
import SwiftUI

/// Why runs couldn't be read, for an app that doesn't bring its own through `GitCIHost.unavailable`.
struct CIUnavailableView: View {
    @Environment(\.gitStyle) private var style
    let failure: HostLoadFailure
    var isLoading = false
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: GitMetrics.Spacing.md) {
            Image(systemName: "play.circle")
                .font(style.font(28))
                .foregroundStyle(style.textSecondary)
                .frame(width: 56, height: 56)
                .background(style.subtleFill, in: Circle())
            Text(title)
                .font(style.font(15, .semibold))
                .foregroundStyle(style.textPrimary)
            Text(subtitle)
                .font(style.font(13))
                .foregroundStyle(style.textSecondary)
                .multilineTextAlignment(.center)
                .padding(.bottom, GitMetrics.Spacing.sm)
            if let message {
                GitBanner(symbol: "exclamationmark.triangle", message: message)
                    .frame(maxWidth: 560)
            }
            if canRetry {
                Button("Try Again", action: onRetry)
                    .disabled(isLoading)
            }
        }
        .padding(GitMetrics.Spacing.xl)
    }

    private var title: String {
        switch failure {
        case .notSignedIn(let kind): "Sign In to \(kind.displayName) Again"
        case .noAccount(let kind, _): "Add a \(kind.displayName) Account"
        case .noHostedRemote: "No Hosted Remote"
        case .unsupportedHost(let kind): "\(kind.displayName) Isn\u{2019}t Supported Yet"
        case .forbidden: "No Access to Workflow Runs"
        case .other: "Couldn\u{2019}t Load Workflow Runs"
        }
    }

    private var subtitle: String {
        switch failure {
        case .notSignedIn(let kind): "\(kind.displayName) refused the saved token; it may have expired or been revoked."
        case .noAccount(let kind, let host): "This repository lives on \(host). Add a \(kind.displayName) account to see its workflow runs."
        case .noHostedRemote: "None of this repository\u{2019}s remotes point at a hosting service."
        case .unsupportedHost(let kind): "Workflow runs from \(kind.displayName) can\u{2019}t be shown yet."
        case .forbidden: "Fine-grained tokens need Actions (read and write) and Contents (read) access to this repository; "
            + "classic tokens need the repo scope."
        case .other: "The service returned an error."
        }
    }

    private var message: String? {
        switch failure {
        case .forbidden(let message), .other(let message): message.isEmpty ? nil : message
        default: nil
        }
    }

    private var canRetry: Bool {
        if case .unsupportedHost = failure { return false }
        return true
    }
}

#Preview {
    VStack {
        CIUnavailableView(failure: .noHostedRemote) {}
        CIUnavailableView(failure: .forbidden("Resource not accessible by personal access token")) {}
    }
    .frame(width: 600, height: 640)
    .background(GitUIStyle.system.surface)
}
#endif
