import SwiftUI

/// Another person's profile: only the visits they've allowed you to read.
struct UserProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var user: UserProfile

    @State private var visits: [Visit]?
    /// Nil until the first load says.
    @State private var isFollowing: Bool?
    @State private var errorMessage: String?
    /// The newest load. An older one that finishes late is ignored.
    @State private var latestLoad = 0
    @State private var showReport = false
    @State private var confirmBlock = false

    private struct Month: Identifiable {
        var title: String
        var visits: [Visit]
        var id: String { title }
    }

    private var isMe: Bool { user.id == model.profile?.id }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                RowDivider(inset: 0).padding(.top, 18)
                SectionTitle("Visits").padding(.top, 8)
                visitList.padding(.top, 6)
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 4)
            .padding(.bottom, Theme.spacing)
            .background(alignment: .top) { TitleShapes() }
            .stickersBelow(.people)
        }
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isMe {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Report \(user.displayName)", systemImage: "flag") { showReport = true }
                        Button("Block \(user.displayName)", systemImage: "hand.raised", role: .destructive) { confirmBlock = true }
                    } label: {
                        Label("Options for \(user.displayName)", systemImage: "ellipsis.circle")
                    }
                }
            }
        }
        .sheet(isPresented: $showReport) {
            ReportSheet(target: .user(user.id), title: "Report \(user.displayName)")
        }
        .confirmationDialog("Block \(user.displayName)?", isPresented: $confirmBlock, titleVisibility: .visible) {
            AsyncButton("Block", role: .destructive) {
                try await model.setBlocked(user, blocked: true)
                model.toast = "\(user.displayName) is blocked"
                dismiss()
            }
        } message: {
            Text("You won't see each other's reviews or find each other in search, and any follow between you ends. They aren't told. You can unblock them in Settings, on your Profile.")
        }
        .refreshable { await load() }
        .task { await load() }
        // Other people live on the Friends mint, whichever tab opened them.
        .ground(.friends)
    }

    // MARK: Who they are

    /// A big avatar with the follow state beside it, then the name set big and the handle.
    /// When large text leaves no room beside the avatar, the follow control goes under it.
    private var header: some View {
        let showsFollow = !isMe && (isFollowing != nil || errorMessage == nil)
        return VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    Avatar(profile: user, size: 88)
                    Spacer(minLength: 0)
                    if showsFollow { followButton }
                }
                VStack(alignment: .leading, spacing: 12) {
                    Avatar(profile: user, size: 88)
                    if showsFollow { followButton }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(user.displayName)
                    .font(.display(.largeTitle))
                    .foregroundStyle(Theme.ink)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if model.isDemo { DemoBadge(label: "Demo profile, not a real person") }
            }
            .padding(.top, 14)
            Text("@\(user.username)").font(.subheadline).foregroundStyle(Theme.inkSoft)
                .padding(.top, 2)
            if showsFollow { followNote.padding(.top, 8) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Holds its place but stays hidden until the follow is known, so the button never offers
    /// the wrong thing.
    private var followButton: some View {
        FollowButton(user: user, isFollowing: isFollowing ?? false, prominence: .primary) { nowFollowing in
            isFollowing = nowFollowing
            Task { await load() }
        }
        .modifier(HiddenUntilKnown(isKnown: isFollowing != nil))
    }

    private var followNote: some View {
        Text(isFollowing == true
            ? "You can see public and followers-only reviews."
            : "Follow to see reviews shared with followers.")
            .font(.footnote)
            .foregroundStyle(Theme.inkSoft)
            .modifier(HiddenUntilKnown(isKnown: isFollowing != nil))
    }

    // MARK: Visits

    @ViewBuilder
    private var visitList: some View {
        if let visits {
            if visits.isEmpty {
                Text(emptyMessage).font(.subheadline).foregroundStyle(Theme.inkSoft)
                    .padding(.vertical, 8)
            } else {
                // Lazy, and flat: each month's title and each visit is its own row, so photos
                // load only as their visits scroll into view, not a month at a time.
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(months(of: visits)) { month in
                        Text(month.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                            .accessibilityAddTraits(.isHeader)
                            .padding(.top, 10)
                        ForEach(Array(month.visits.enumerated()), id: \.element.id) { index, visit in
                            VStack(alignment: .leading, spacing: 0) {
                                if index > 0 { RowDivider(inset: 0) }
                                visitRow(visit)
                            }
                        }
                    }
                }
                ProviderAttribution(isDemo: model.isDemo, thirdParty: nil)
                    .padding(.top, 16)
            }
        } else if let errorMessage {
            ErrorBanner(message: errorMessage) { Task { await load() } }
                .padding(.top, 8)
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
        }
    }

    private func visitRow(_ visit: Visit) -> some View {
        NavigationLink(value: Route.visit(visit, author: user)) {
            VisitRowBlock(visit: visit)
                .padding(.vertical, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emptyMessage: String {
        if isMe || isFollowing == true { return "Nothing shared with you yet." }
        let firstName = user.displayName.split(separator: " ").first.map(String.init) ?? user.displayName
        return "No public reviews. Follow \(firstName) to see any shared with followers."
    }

    /// Visits arrive newest first, so each month is one run of them.
    private func months(of visits: [Visit]) -> [Month] {
        var months: [Month] = []
        for visit in visits {
            let title = visit.visitedOn.formatted(.dateTime.month(.wide).year())
            if months.last?.title == title {
                months[months.count - 1].visits.append(visit)
            } else {
                months.append(Month(title: title, visits: [visit]))
            }
        }
        return months
    }

    private func load() async {
        latestLoad += 1
        let request = latestLoad
        errorMessage = nil
        do {
            let follows = try await model.loadFollowing().contains { $0.id == user.id }
            guard request == latestLoad else { return }
            isFollowing = follows
            let loaded = try await model.loadVisits(of: user)
            guard request == latestLoad else { return }
            visits = loaded
        } catch {
            // Leaving the screen cancels the load, which is no error.
            if request == latestLoad, !Task.isCancelled, visits == nil { errorMessage = error.localizedDescription }
        }
    }
}

/// Keeps a control's room but hides it, and keeps it from being used or read, until what it
/// should say is known.
private struct HiddenUntilKnown: ViewModifier {
    var isKnown: Bool

    func body(content: Content) -> some View {
        content
            .opacity(isKnown ? 1 : 0)
            .disabled(!isKnown)
            .accessibilityHidden(!isKnown)
    }
}
