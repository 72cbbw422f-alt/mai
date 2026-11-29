#if os(iOS)
import AuthenticationServices
import Foundation
import UIKit

/// Presents Google's OAuth consent flow in Apple's system authentication session.
@MainActor
public final class GmailOAuthSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var activeSession: ASWebAuthenticationSession?

    public override init() {
        super.init()
    }

    public func authorize(
        configuration: GmailOAuthConfiguration,
        transaction: GmailOAuthTransaction
    ) async throws -> String {
        guard configuration.isConfigured,
              let callbackScheme = configuration.redirectURI.scheme,
              !callbackScheme.isEmpty else {
            throw MailProviderError.invalidAccount
        }

        let authorizationURL = try configuration.authorizationURL(
            state: transaction.state,
            codeChallenge: transaction.codeChallenge
        )

        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: authorizationURL,
                callbackURLScheme: callbackScheme
            ) { [weak self] callbackURL, error in
                self?.activeSession = nil

                if let error = error as? ASWebAuthenticationSessionError,
                   error.code == .canceledLogin {
                    continuation.resume(throwing: MailProviderError.authorizationCancelled)
                    return
                }

                if let error {
                    continuation.resume(throwing: error)
                    return
                }

                guard let callbackURL else {
                    continuation.resume(throwing: GmailOAuthError.missingAuthorizationCode)
                    return
                }

                do {
                    let code = try transaction.authorizationCode(
                        from: callbackURL,
                        expectedRedirectURI: configuration.redirectURI
                    )
                    continuation.resume(returning: code)
                } catch {
                    continuation.resume(throwing: error)
                }
            }

            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            activeSession = session

            guard session.start() else {
                activeSession = nil
                continuation.resume(throwing: MailProviderError.authorizationCancelled)
                return
            }
        }
    }

    public func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    public func cancel() {
        activeSession?.cancel()
        activeSession = nil
    }
}
#endif
