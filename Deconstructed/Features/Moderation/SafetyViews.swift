import SwiftUI

/// Shown once after sign-in. The backend refuses new reviews until this has been accepted.
struct TermsGateView: View {
    @Environment(AppModel.self) private var model

    /// The summary one sentence at a time. Split from the shared wording, so the list someone
    /// agrees to can never say something different from the rules shown elsewhere.
    private static let rules: [String] = {
        let summary = CommunityRules.summary
        var sentences: [String] = []
        summary.enumerateSubstrings(in: summary.startIndex..<summary.endIndex, options: .bySentences) { sentence, _, _, _ in
            if let sentence { sentences.append(sentence.trimmed) }
        }
        return sentences
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                rulesList
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, Theme.spacing)
            }
            .floatingFooter {
                AsyncButton("I agree") { try await model.acceptTerms() }
                    .buttonStyle(.primary)
                    .padding(.horizontal, Theme.margin)
                    .padding(.vertical, 10)
            }
            .screenBackground()
            .navigationTitle("Before you post")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Sign out") { Task { await model.signOut() } }
                }
            }
        }
        // Before the tabs, on the account's own paper.
        .ground(.profile)
    }

    /// The rules as flat rows on the ground, each under a rule, numbered in Bricolage.
    private var rulesList: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionTitle("Community rules")
            VStack(alignment: .leading, spacing: 0) {
                RowDivider(inset: 0)
                ForEach(Array(Self.rules.enumerated()), id: \.element) { index, rule in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.display(.title3))
                            .foregroundStyle(Theme.ink)
                            .frame(minWidth: 22, alignment: .leading)
                            .accessibilityHidden(true)
                        Text(rule).font(.body).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 12)
                    RowDivider(inset: 0)
                }
            }
            Text(CommunityRules.enforcement)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 20, lineSpacing: 0) {
                legalLink("Terms of Use", url: AppLinks.terms)
                legalLink("Privacy Policy", url: AppLinks.privacy)
            }
            .padding(.vertical, -8) // full-height targets without extra space round them
        }
    }

    private func legalLink(_ title: String, url: URL) -> some View {
        Link(destination: url) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .underline()
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .accessibilityHint("Opens in your browser")
    }
}

/// Files a report on a review, a photo or a person.
struct ReportSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var target: ReportTarget
    var title: String

    /// Nothing is chosen to begin with, so a hurried report can't be filed under the wrong reason.
    @State private var reason: ReportReason?
    @State private var details = ""
    @State private var errorMessage: String?
    @State private var isSending = false

    private static let topID = "top"

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    content
                        .padding(.horizontal, Theme.margin)
                        .padding(.vertical, Theme.spacing)
                        .id(Self.topID)
                }
                .scrollDismissesKeyboard(.interactively)
                .floatingFooter { footer }
                .onChange(of: errorMessage) { _, message in
                    // The banner is at the top, which the keyboard may have pushed out of sight.
                    if message != nil { withAnimation { proxy.scrollTo(Self.topID, anchor: .top) } }
                }
            }
            .screenBackground()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }
        .presentationDetents([.large])
        // On the paper it was opened from, never on glass.
        .presentationBackgroundGround()
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Theme.spacing) {
            if let errorMessage { ErrorBanner(message: errorMessage) }
            SectionTitle("What's wrong?", detail: "Reports are private. The person you report isn't told who sent it.")
            VStack(spacing: 0) {
                RowDivider(inset: 0)
                ForEach(ReportReason.allCases) { option in
                    reasonRow(option)
                    RowDivider(inset: 0)
                }
            }
            .sensoryFeedback(.selection, trigger: reason)
            if reason != nil {
                TextField("Anything else we should know (optional)", text: $details, axis: .vertical)
                    .lineLimit(2...5)
                    .inputField()
                    .transition(.opacity)
            }
        }
    }

    private func reasonRow(_ option: ReportReason) -> some View {
        let isChosen = option == reason
        return Button {
            withAnimation(Motion.pop) { reason = option }
        } label: {
            HStack(spacing: 12) {
                // The chosen reason is circled by the pen ring.
                Text(option.title)
                    .font(.body.weight(isChosen ? .semibold : .regular))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .penRing(isChosen, inset: EdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 10), stretch: true)
                    .padding(.leading, -6)
                Spacer(minLength: 8)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? [.isSelected] : [])
    }

    private var footer: some View {
        VStack(spacing: 8) {
            Text("We review reports within 24 hours.").font(.caption).foregroundStyle(Theme.inkSoft)
            Button(isSending ? "Sending…" : "Send report") { send() }
                .buttonStyle(.primary)
                .disabled(reason == nil || isSending)
                .accessibilityHint(reason == nil ? "Choose what's wrong first" : "")
        }
        .padding(.horizontal, Theme.margin)
        .padding(.vertical, 10)
    }

    private func send() {
        guard let reason else { return }
        isSending = true
        errorMessage = nil
        Task {
            defer { isSending = false }
            do {
                try await model.report(target, reason: reason, details: details)
                model.toast = "Thanks. Your report was sent."
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

struct BlockedPeopleView: View {
    @Environment(AppModel.self) private var model
    @State private var people: [UserProfile]?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let people {
                    if people.isEmpty {
                        EmptyState(symbol: "hand.raised", title: "No one blocked",
                                   message: "Block someone from their profile. You won't see each other's reviews or find each other in search.")
                    } else {
                        VStack(spacing: 0) {
                            RowDivider(inset: 0)
                            ForEach(people) { person in
                                row(person)
                                RowDivider(inset: 0)
                            }
                        }
                    }
                } else if let errorMessage {
                    ErrorBanner(message: errorMessage) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Blocked people")
        .navigationBarTitleDisplayMode(.large)
        .task { await load() }
    }

    private func row(_ person: UserProfile) -> some View {
        HStack(spacing: 12) {
            PersonLabel(profile: person)
            Spacer(minLength: 4)
            AsyncButton {
                try await model.setBlocked(person, blocked: false)
                people?.removeAll { $0.id == person.id }
            } label: {
                Text("Unblock")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                    .underline()
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.squish)
            .fixedSize()
            .accessibilityLabel("Unblock \(person.displayName)")
        }
        .padding(.vertical, 8)
    }

    private func load() async {
        do {
            people = try await model.loadBlockedUsers()
            errorMessage = nil
        } catch {
            if people == nil { errorMessage = error.localizedDescription }
        }
    }
}

/// Open reports, oldest first. Only moderators reach this, and the backend checks again.
struct ModerationQueueView: View {
    @Environment(AppModel.self) private var model
    @State private var reports: [ContentReport]?
    @State private var errorMessage: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) {
                if model.isDemo {
                    Label {
                        Text("Demo mode: anyone can moderate here, so you can try the queue. Report something, then come back.")
                            .foregroundStyle(Theme.ink)
                    } icon: {
                        Image(systemName: "theatermasks").foregroundStyle(Theme.warning)
                    }
                    .font(.footnote)
                }
                if let reports {
                    if reports.isEmpty {
                        EmptyState(symbol: "checkmark.seal", title: "Nothing to review",
                                   message: "New reports appear here, oldest first.")
                    } else {
                        Text(reports.count == 1 ? "1 open report" : "\(reports.count) open reports, oldest first")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    VStack(spacing: 0) {
                        ForEach(reports) { report in
                            RowDivider(inset: 0)
                            ReportCard(report: report) { await load() }
                        }
                        if !reports.isEmpty { RowDivider(inset: 0) }
                    }
                } else if let errorMessage {
                    ErrorBanner(message: errorMessage) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.vertical, Theme.spacing)
        }
        .screenBackground()
        .navigationTitle("Moderation queue")
        .navigationBarTitleDisplayMode(.large)
        .refreshable { await load() }
        .task { await load() }
    }

    private func load() async {
        do {
            reports = try await model.loadOpenReports()
            errorMessage = nil
        } catch {
            if reports == nil { errorMessage = error.localizedDescription }
        }
    }
}

private struct ReportCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var report: ContentReport
    var onResolved: () async -> Void

    @State private var pendingAction: ModerationAction?

    private var snapshot: ReportSnapshot { report.snapshot }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Tag(text: report.targetKind.title, symbol: "flag", tone: .warning)
                Tag(text: report.reason.title)
            }
            Text("\(snapshot.displayName) · @\(snapshot.username)")
                .font(.display(.headline, weight: .bold)).foregroundStyle(Theme.ink)
            Text(report.createdAt.visitFormatted).font(.caption).foregroundStyle(Theme.inkSoft)
            if !report.details.isEmpty {
                Text("Reporter: \(report.details)").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            if !snapshot.notes.isEmpty {
                Text(snapshot.notes).font(.body).foregroundStyle(Theme.ink)
            }
            if !snapshot.dishes.isEmpty {
                Text("Ordered: \(snapshot.dishes.joined(separator: ", "))").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            if let system = snapshot.systemName {
                Text("Rated with: \(system)").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
            if !snapshot.photoPaths.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(snapshot.photoPaths, id: \.self) { path in
                            PhotoThumbnail(photo: VisitPhoto(id: UUID(uuidString: path) ?? UUID(), storagePath: path), size: 120)
                        }
                    }
                }
            }
            actions.padding(.top, 4)
        }
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog(confirmTitle, isPresented: Binding(get: { pendingAction != nil }, set: { if !$0 { pendingAction = nil } }),
                            titleVisibility: .visible, presenting: pendingAction) { action in
            AsyncButton("Confirm", role: action == .dismiss ? nil : .destructive) {
                try await model.moderate(report, action: action)
                model.toast = "Report closed"
                await onResolved()
            }
        } message: { action in
            Text(confirmMessage(action))
        }
    }

    /// Dismissing is the dark pill and comes first, so a harmless report isn't behind the
    /// removals; acting sits beside it, sunk into the ground.
    private var actions: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button("Dismiss") { pendingAction = .dismiss }
                .buttonStyle(.primary)
                .accessibilityLabel("Dismiss report about \(snapshot.displayName)")
            Menu {
                Button(report.targetKind.removeTitle, systemImage: "trash", role: .destructive) { pendingAction = .removeContent }
                Button("Ban account", systemImage: "nosign", role: .destructive) { pendingAction = .ban }
                Button("Delete account", systemImage: "person.crop.circle.badge.xmark", role: .destructive) { pendingAction = .deleteAccount }
            } label: {
                // A sunk pill as tall as the dark one beside it, drawn here because button styles don't reliably reach a menu.
                Text("Take action")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, minHeight: 28)
                    .padding(.vertical, 13)
                    .padding(.horizontal, 18)
                    .contentShape(Capsule())
                    .background(Theme.fill, in: Capsule())
            }
            .accessibilityLabel("Take action on report about \(snapshot.displayName)")
        }
    }

    private var confirmTitle: String {
        switch pendingAction {
        case .removeContent: report.targetKind.removeTitle + "?"
        case .ban: "Ban @\(snapshot.username)?"
        case .deleteAccount: "Delete @\(snapshot.username)?"
        default: "Dismiss this report?"
        }
    }

    private func confirmMessage(_ action: ModerationAction) -> String {
        switch action {
        case .dismiss: "Nothing changes and the report is closed."
        case .removeContent: "This is removed for everyone and can't be undone. The report keeps a copy of the text."
        case .ban: "They can't sign in again, and their profile and reviews are hidden from everyone. Open reports about them are closed."
        case .deleteAccount: "This permanently removes the account and everything in it. They could sign up again, so ban instead if that's a concern."
        }
    }
}
