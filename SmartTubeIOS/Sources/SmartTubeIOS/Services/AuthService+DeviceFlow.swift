import Foundation
import SmartTubeIOSCore

extension AuthService {

    // MARK: - Device Code request

    struct DeviceCodeResponse {
        let deviceCode: String
        let userCode: String
        let verificationURL: String
        let expiresIn: Int
        let interval: Int
    }

    func requestDeviceCode(creds: YouTubeClientCredentials) async throws -> DeviceCodeResponse {
        var req = URLRequest(url: Self.deviceCodeURL)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = formEncode([
            "client_id": creds.clientId,
            "client_secret": creds.clientSecret,
            "scope": scope,
        ])

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw AuthError.deviceCodeRequestFailed
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let deviceCode = json["device_code"] as? String,
            let userCode = json["user_code"] as? String,
            let verURL = json["verification_url"] as? String,
            let expiresIn = json["expires_in"] as? Int
        else { throw AuthError.deviceCodeRequestFailed }

        return DeviceCodeResponse(
            deviceCode: deviceCode,
            userCode: userCode,
            verificationURL: verURL,
            expiresIn: expiresIn,
            interval: json["interval"] as? Int ?? 5
        )
    }

    // MARK: - Polling

    /// Tokens returned by a successful device-code exchange, not yet applied to the session.
    struct DeviceTokenGrant {
        let accessToken: String
        let refreshToken: String?
        let expiresIn: TimeInterval?
    }

    /// OAuth error codes that are safe to log. Anything else is logged as "other", so server-supplied text
    /// never reaches os.Logger or Crashlytics.
    static let loggableOAuthErrors: Set<String> = [
        "authorization_pending", "slow_down", "access_denied", "expired_token", "invalid_grant",
        "invalid_client", "unauthorized_client", "invalid_request", "unsupported_grant_type",
    ]

    static func loggableOAuthError(_ code: String?) -> String {
        guard let code else { return "none" }
        return loggableOAuthErrors.contains(code) ? code : "other"
    }

    /// Polls until the user approves, the code expires, or the sign-in is cancelled or replaced.
    ///
    /// A device code can be exchanged only once, so the exchange is awaited directly inside this (owned) task and
    /// its result is applied only while `attempt` is still the current sign-in. Polling never restarts with the
    /// same code. The loop survives the app being suspended while the user approves in Safari.
    func pollForToken(
        deviceCode: String,
        interval initialInterval: TimeInterval,
        creds: YouTubeClientCredentials,
        expiresAt: Date,
        attempt: Int
    ) async {
        authLog.notice("Starting poll loop (interval \(Int(initialInterval))s)")
        var interval = initialInterval

        while isCurrentSignIn(attempt) {
            // Never sleep past the activation deadline, so expiry is reported as soon as it happens.
            let wait = min(interval, max(expiresAt.timeIntervalSinceNow, 0))
            try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
            guard isCurrentSignIn(attempt) else { break }
            guard Date() < expiresAt else {
                finishSignIn(attempt: attempt, error: AuthError.deviceCodeExpired)
                return
            }

            let grant: DeviceTokenGrant
            do {
                grant = try await requestDeviceTokens(deviceCode: deviceCode, creds: creds)
            } catch AuthError.authorizationPending {
                authLog.debug("Polling… (authorization_pending)")
                continue
            } catch AuthError.slowDown {
                // RFC 8628 §3.5: every slow_down adds 5 s for the rest of this attempt.
                interval += 5
                authLog.notice("slow_down received — interval now \(Int(interval))s")
                continue
            } catch let urlError as URLError {
                guard isCurrentSignIn(attempt), urlError.code != .cancelled else { break }
                if urlError.code == .timedOut { interval += 5 }
                authLog.notice("Network error during poll (transient, retrying): code \(urlError.code.rawValue)")
                continue
            } catch {
                guard isCurrentSignIn(attempt) else { break }
                authLog.error("❌ Poll error: \(String(describing: error))")
                finishSignIn(attempt: attempt, error: error)
                return
            }

            // Cancelled or replaced while the exchange was in flight: drop the tokens.
            guard isCurrentSignIn(attempt) else { break }
            applyTokenGrant(grant)
            finishSignIn(attempt: attempt, error: nil)
            authLog.notice("✅ Token exchanged — fetching user info")
            // The code is redeemed now; a profile failure must not retry the exchange.
            do {
                try await fetchUserInfo()
                authLog.notice("✅ Signed in as \(self.accountName ?? "unknown")")
            } catch {
                authLog.error("Signed in, but fetching user info failed: \(String(describing: error))")
            }
            // Signed out (or a new sign-in started) during the profile fetch: skip the cookie work.
            guard attempt == signInAttempt else { return }
            // Fetch YouTube.com SAPISID cookie for WEB_CREATOR SAPISIDHASH auth.
            // Best-effort: runs in background, failure doesn't block sign-in.
            Task { await self.fetchYouTubeWebCookies() }
            return
        }
        authLog.notice("Poll loop cancelled")
    }

    func isCurrentSignIn(_ attempt: Int) -> Bool {
        attempt == signInAttempt && !Task.isCancelled
    }

    /// Ends the device-code sign-in for `attempt`. Does nothing if a newer attempt, a cancel or a sign-out
    /// replaced it, so a stale poll can't clear a newer attempt's state.
    private func finishSignIn(attempt: Int, error: Error?) {
        guard attempt == signInAttempt else { return }
        if let error { self.error = error }
        pendingActivation = nil
        pollTask = nil
    }

    private func applyTokenGrant(_ grant: DeviceTokenGrant) {
        accessToken = grant.accessToken
        if let r = grant.refreshToken { refreshToken = r }
        if let exp = grant.expiresIn {
            tokenExpiry = Date().addingTimeInterval(exp - 60)
        }
        isSignedIn = true
        saveToKeychain()
        scheduleProactiveRefresh()
    }

    /// Performs one device-code token request. Mutates no state; the caller decides whether to apply the grant.
    func requestDeviceTokens(deviceCode: String, creds: YouTubeClientCredentials) async throws -> DeviceTokenGrant {
        var req = URLRequest(url: Self.tokenURL)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = formEncode([
            "code": deviceCode,
            "client_id": creds.clientId,
            "client_secret": creds.clientSecret,
            "grant_type": "http://oauth.net/grant_type/device/1.0",
        ])

        let (data, response) = try await URLSession.shared.data(for: req)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            authLog.error("❌ Token exchange: non-JSON response, HTTP \(statusCode)")
            throw AuthError.tokenExchangeFailed
        }

        // RFC 8628 §3.5 error codes
        if let oauthError = json["error"] as? String {
            if oauthError != "authorization_pending" && oauthError != "slow_down" {
                authLog.error("❌ Token exchange error: HTTP \(statusCode) error=\(Self.loggableOAuthError(oauthError))")
            }
            switch oauthError {
            case "authorization_pending": throw AuthError.authorizationPending
            case "slow_down": throw AuthError.slowDown
            case "access_denied": throw AuthError.cancelled
            case "expired_token": throw AuthError.deviceCodeExpired
            // invalid_grant: already exchanged, revoked or issued to another client. Not retryable.
            case "invalid_grant": throw AuthError.deviceCodeRejected
            default: throw AuthError.tokenExchangeFailed
            }
        }

        guard (200..<300).contains(statusCode), let accessToken = json["access_token"] as? String else {
            authLog.error("❌ Token exchange: HTTP \(statusCode) without an access token")
            throw AuthError.tokenExchangeFailed
        }
        return DeviceTokenGrant(
            accessToken: accessToken,
            refreshToken: json["refresh_token"] as? String,
            expiresIn: json["expires_in"] as? TimeInterval)
    }
}
