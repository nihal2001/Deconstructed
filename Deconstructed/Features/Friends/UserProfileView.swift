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
            VStack(alignment: .leading, spacing: Theme.spacing) {
                header
                if !isMe, isFollowing != nil || errorMessage == nil { followSection }
                SectionTitle("Visits")
                visitList
            }
            .padding(Theme.spacing)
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
    }

    // MARK: Who they are

    private var header: some View {
        HStack(spacing: 14) {
            Avatar(profile: user, size: 64)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(user.displayName)
                        .font(.display(.title2, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    if model.isDemo { DemoBadge(label: "Demo profile, not a real person") }
                }
                Text("@\(user.username)").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Holds its place but stays hidden until the follow is known, so the button never offers
    /// the wrong thing.
    private var followSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            FollowButton(user: user, isFollowing: isFollowing ?? false, prominence: .primary) { nowFollowing in
                isFollowing = nowFollowing
                Task { await load() }
            }
            Text(isFollowing == true
                ? "You can see public and followers-only reviews."
                : "Follow to see reviews shared with followers.")
                .font(.footnote)
                .foregroundStyle(Theme.inkSoft)
        }
        .opacity(isFollowing == nil ? 0 : 1)
        .disabled(isFollowing == nil)
        .accessibilityHidden(isFollowing == nil)
    }

    // MARK: Visits

    @ViewBuilder
    private var visitList: some View {
        if let visits {
            if visits.isEmpty {
                Text(emptyMessage).font(.subheadline).foregroundStyle(Theme.inkSoft).card()
            } else {
                ForEach(months(of: visits)) { month in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(month.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                            .accessibilityAddTraits(.isHeader)
                        RowPanel(month.visits) { visitRow($0) }
                    }
                }
                ProviderAttribution(isDemo: model.isDemo, thirdParty: nil)
            }
        } else if let errorMessage {
            ErrorBanner(message: errorMessage) { Task { await load() } }
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 30)
        }
    }

    private func visitRow(_ visit: Visit) -> some View {
        NavigationLink(value: Route.visit(visit, author: user)) {
            VisitScoreBlock(visit: visit, showsDate: true)
                .padding(14)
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
