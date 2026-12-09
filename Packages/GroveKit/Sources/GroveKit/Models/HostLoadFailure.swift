// Models/HostLoadFailure.swift
// GroveKit

import Foundation

/// Why a host-backed list couldn't load, so the view can offer the right fix.
public nonisolated enum HostLoadFailure: Equatable, Sendable {
    case notSignedIn(HostingServiceKind)
    /// A REST service with no account for this host in Preferences > Accounts.
    case noAccount(HostingServiceKind, host: String)
    case noHostedRemote
    /// Grove knows the service but doesn't offer this feature on it yet.
    case unsupportedHost(HostingServiceKind)
    /// The token works but isn't allowed to do this (HTTP 403).
    case forbidden(String)
    case other(String)

    public init(_ error: Error) {
        if let hosting = error as? HostingError {
            switch hosting {
            case .notSignedIn(let kind): self = .notSignedIn(kind)
            case .noAccount(let kind, let host): self = .noAccount(kind, host: host)
            case .noHostedRemote: self = .noHostedRemote
            case .ciUnsupported(let kind): self = .unsupportedHost(kind)
            case .http(status: 403, let message): self = .forbidden(message)
            case .unsupported, .http: self = .other(hosting.localizedDescription)
            }
            return
        }
        self = .other(error.localizedDescription)
    }
}
