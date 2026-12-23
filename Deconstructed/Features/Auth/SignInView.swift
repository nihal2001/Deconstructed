import AuthenticationServices
import CryptoKit
import SwiftUI

/// Asks Apple to confirm the signed-in person, for the code that lets the server revoke their
/// token. Cancelling throws `CancellationError`, so nothing else happens.
@MainActor
final class AppleConfirmation: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    private var continuation: CheckedContinuation<String, Error>?

    static func authorizationCode() async throws -> String {
        let confirmation = AppleConfirmation()
        return try await withCheckedThrowingContinuation { continuation in
            confirmation.continuation = continuation
            let controller = ASAuthorizationController(authorizationRequests: [ASAuthorizationAppleIDProvider().createRequest()])
            controller.delegate = confirmation
            controller.presentationContextProvider = confirmation
            controller.performRequests()
        }
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
              let data = credential.authorizationCode, let code = String(data: data, encoding: .utf8) else {
            continuation?.resume(throwing: BackendError.other("Apple didn't confirm this account. Nothing was deleted. Try again."))
            continuation = nil
            return
        }
        continuation?.resume(returning: code)
        continuation = nil
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        let cancelled = (error as? ASAuthorizationError)?.code == .canceled
        continuation?.resume(throwing: cancelled ? CancellationError() : BackendError.other("Apple didn't confirm this account. Nothing was deleted. Try again."))
        continuation = nil
    }
}

struct SignInView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var nonce = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var showsSample = false

    private static let sampleID = "sample"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 28) {
                        intro
                        if showsSample { sample.id(Self.sampleID).transition(.opacity) }
                        if model.isDemo { buildNote }
                    }
                    .padding(.horizontal, 24)
                    .padding(.bottom, 24)
                }
            }
            .floatingFooter { footer(proxy) }
            .onChange(of: showsSample) { _, shown in
                // Once the example is in the page, take the reader to it.
                guard shown else { return }
                withAnimation(reduceMotion ? nil : .snappy) { proxy.scrollTo(Self.sampleID, anchor: .top) }
            }
        }
        .screenBackground()
        // Sign in sits at night: aubergine paper, pale ink.
        .ground(.total)
        // Pale status bar text on the dark ground.
        .preferredColorScheme(.dark)
    }

    /// Four famous dishes cut from paper, spilling off the edges of the top half.
    private var hero: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let unit = min(w, h * 0.975)
            ZStack {
                dish("ramen", size: unit * 0.47, x: w * 0.18, y: h * 0.29)
                dish("pizza", size: unit * 0.45, x: w * 0.86, y: h * 0.22)
                dish("tacos", size: unit * 0.38, x: w * 0.23, y: h * 0.76)
                dish("nigiri", size: unit * 0.44, x: w * 0.65, y: h * 0.69)
            }
        }
        .containerRelativeFrame(.vertical) { height, _ in
            height * (typeSize.isAccessibilitySize ? 0.28 : 0.5)
        }
        .accessibilityHidden(true)
    }

    private func dish(_ key: String, size: CGFloat, x: CGFloat, y: CGFloat) -> some View {
        DishArt(key: key)
            .frame(width: size, height: size)
            .position(x: x, y: y)
    }

    /// The wordmark, what the app is for, and a score's tally strip.
    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Deconstructed")
                .font(.display(.largeTitle))
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            Text("Restaurant scores you can explain. Pick a rubric, score each part, and the total takes care of itself.")
                .font(.body)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            if let version = StarterSystems.catalog.versions.first {
                ScoreBar(version: version, scores: Self.sampleScores(version))
                    .padding(.top, 4)
            }
        }
    }

    private static func sampleScores(_ version: SystemVersion) -> [UUID: Int] {
        DemoSeed.scoreMap(version, [4, 2, 1, 1])
    }

    /// A static example of the idea, drawn with the same components as real scores.
    private var sample: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("How a score is built").font(.footnote.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            if let version = StarterSystems.catalog.versions.first {
                let scores = Self.sampleScores(version)
                ScoreHeader(version: version, scores: scores, total: 8, systemName: "General", diameter: 88)
                BreakdownList(version: version, scores: scores, showsDescriptions: false)
            }
        }
        .padding(.top, 18)
        .overlay(alignment: .top) { RowDivider(inset: 0) }
    }

    /// Why this is a demo. What matters before going in is beside the button instead.
    private var buildNote: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("This build has no Google or Supabase credentials, so it runs a self-contained demo.")
                .font(.subheadline)
            #if DEBUG
            if !model.environment.config.missingCredentials.isEmpty {
                Text("Missing: " + model.environment.config.missingCredentials.joined(separator: ", "))
                    .font(.caption.monospaced())
            }
            #endif
            // At these sizes it would leave the pinned bar no room for anything else.
            if typeSize.isAccessibilitySize { demoNotice.padding(.top, 8) }
        }
        .foregroundStyle(Theme.inkSoft)
    }

    private var demoNotice: some View {
        VStack(alignment: .leading, spacing: 6) {
            DemoBadge()
            Text("Every restaurant and person in the demo is invented, and nothing leaves this device.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Getting in

    /// Pinned, so the way in is on screen whatever the size of the phone or the text.
    private func footer(_ proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.isDemo, !typeSize.isAccessibilitySize { demoNotice }
            if let errorMessage {
                ErrorBanner(message: errorMessage)
                    // Solid behind the banner's light wash, so the page doesn't show through it.
                    .background(Ground.total.color, in: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous))
            }
            if model.isDemo { demoButton } else { appleButton }
            sampleLink(proxy).frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    /// Opens the worked example in the page and takes you to it.
    private func sampleLink(_ proxy: ScrollViewProxy) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .snappy) { showsSample.toggle() }
        } label: {
            Text("How a score is built")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Theme.inkSoft)
                .underline()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.squish)
        .accessibilityValue(showsSample ? "Shown" : "Hidden")
    }

    private var appleButton: some View {
        SignInWithAppleButton(.signIn) { request in
            nonce = Self.randomNonce()
            request.requestedScopes = [.fullName]
            request.nonce = Self.sha256(nonce)
        } onCompletion: { result in
            handle(result)
        }
        // White on the dark ground, as Apple asks for dark backgrounds.
        .signInWithAppleButtonStyle(.white)
        .frame(height: 52)
        .clipShape(Capsule())
        .disabled(isWorking)
    }

    private var demoButton: some View {
        Button("Explore the demo") {
            isWorking = true
            Task {
                defer { isWorking = false }
                do { try await model.signInDemo() } catch { errorMessage = error.localizedDescription }
            }
        }
        .buttonStyle(.primary)
        .disabled(isWorking)
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .failure(let error):
            // Cancelling the sheet is not an error worth showing.
            if (error as? ASAuthorizationError)?.code != .canceled {
                errorMessage = "Sign in with Apple didn't complete. \(error.localizedDescription)"
            }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8) else {
                errorMessage = "Apple didn't return an identity token. Please try again."
                return
            }
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
            isWorking = true
            Task {
                defer { isWorking = false }
                do {
                    try await model.signInWithApple(idToken: token, nonce: nonce, displayName: name)
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private static func randomNonce(length: Int = 32) -> String {
        let characters = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in characters.randomElement(using: &generator)! })
    }

    private static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
