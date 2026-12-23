import SwiftUI

struct FriendsView: View {
    @Environment(AppModel.self) private var model

    private enum Pane: Hashable, CaseIterable {
        case feed, following, followers
    }

    @State private var path = NavigationPath()
    @State private var pane: Pane = .feed
    @State private var feed: [FeedItem]?
    @State private var feedError: String?
    /// The newest feed load. An older one that finishes late is ignored.
    @State private var latestFeedLoad = 0
    /// Nil until loaded. Keeps people unfollowed since then, so a second tap restores them.
    @State private var following: [UserProfile]?
    @State private var unfollowed: Set<UUID> = []
    @State private var followers: [UserProfile]?
    @State private var peopleError: String?
    /// Counts changes made here, so lists fetched before one can't undo it.
    @State private var peopleChanges = 0
    @State private var followerToRemove: UserProfile?
    @State private var confirmRemove = false

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    TabTitleRow(title: "Friends") {
                        TabGlyphButton(title: "Find people", symbol: "person.badge.plus", action: findPeople)
                    }
                    SegmentedChips(title: "Section", options: Pane.allCases, selection: $pane) { title(of: $0) }
                        .padding(.top, 6)
                    RowDivider(inset: 0).padding(.top, 10)

                    switch pane {
                    case .feed: feedPane
                    case .following: followingPane
                    case .followers: followersPane
                    }
                }
                .padding(.horizontal, Theme.margin)
                .padding(.top, 8)
                .padding(.bottom, Theme.spacing)
                // Between the title and "Find people".
                .background(alignment: .top) { TitleStickers(set: .friends, size: 70, trailing: 84, top: 2) }
                .stickersBelow(.friends)
            }
            .screenBackground()
            // The title is set big in the page, with "Find people" beside it, so the bar is hidden
            // here. The title still names the screen for the Back button of anything pushed.
            .navigationTitle("Friends")
            .toolbar(.hidden, for: .navigationBar)
            .appRoutes()
            .navigationDestination(for: FindPeopleDestination.self) { _ in FindPeopleView().clearsFloatingBar() }
            .onChange(of: model.tabToReset, initial: true) { _, tab in
                guard tab == .friends else { return }
                path = NavigationPath()
                model.tabToReset = nil
            }
            .confirmationDialog("Remove \(followerToRemove?.displayName ?? "this person") as a follower?",
                                isPresented: $confirmRemove, titleVisibility: .visible, presenting: followerToRemove) { follower in
                AsyncButton("Remove", role: .destructive) { try await remove(follower) }
            } message: { _ in
                Text("They won't be able to read reviews you share with followers.")
            }
            .refreshable { await reload() }
            .task(id: model.relationshipToken) { await reload() }
        }
    }

    private func title(of pane: Pane) -> String {
        switch pane {
        case .feed: "Feed"
        case .following: following.map { "Following \($0.count - unfollowed.count)" } ?? "Following"
        case .followers: followers.map { "Followers \($0.count)" } ?? "Followers"
        }
    }

    private func findPeople() { path.append(FindPeopleDestination()) }

    // MARK: Feed

    @ViewBuilder
    private var feedPane: some View {
        if let feed {
            if feed.isEmpty {
                EmptyState(symbol: "person.2", title: "Your feed is quiet",
                           message: "Follow people to see the visits they've chosen to share, with the full breakdown behind each score.",
                           actionTitle: "Find people", action: findPeople)
                    .padding(.top, 8)
            } else {
                // Lazy, so each card's photo loads only as it scrolls into view.
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(feed.enumerated()), id: \.element.id) { index, item in
                        VStack(alignment: .leading, spacing: 0) {
                            if index > 0 { RowDivider(inset: 0) }
                            FeedCard(item: item)
                        }
                    }
                }
                RowDivider(inset: 0)
                Text("You only see reviews people have made public or shared with followers.")
                    .font(.footnote).foregroundStyle(Theme.inkSoft)
                    .padding(.top, 14)
                ProviderAttribution(isDemo: model.isDemo, thirdParty: nil)
                    .padding(.top, 10)
            }
        } else if let feedError {
            ErrorBanner(message: feedError) { Task { await loadFeed() } }
                .padding(.top, 14)
        } else {
            loading
        }
    }

    private var loading: some View {
        ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
    }

    // MARK: People

    @ViewBuilder
    private var followingPane: some View {
        if let following {
            if following.isEmpty {
                EmptyState(symbol: "person.2", title: "You don't follow anyone yet",
                           message: "Follow people to see the visits they share.",
                           actionTitle: "Find people", action: findPeople)
                    .padding(.top, 8)
            } else {
                peopleRows(sorted(following)) { person in
                    PersonRow(person: person) { followButton(person) }
                }
            }
        } else {
            peoplePlaceholder
        }
    }

    @ViewBuilder
    private var followersPane: some View {
        let note = "Followers can read the reviews you share with followers."
        if let followers {
            if followers.isEmpty {
                EmptyState(symbol: "person.2", title: "No followers yet", message: note).padding(.top, 8)
            } else {
                Text(note).font(.footnote).foregroundStyle(Theme.inkSoft).padding(.top, 12)
                peopleRows(sorted(followers)) { follower in
                    PersonRow(person: follower) {
                        followButton(follower)
                        followerMenu(follower)
                    }
                }
            }
        } else {
            peoplePlaceholder
        }
    }

    /// People as plain rows on the ground, split by rules from the name onwards.
    private func peopleRows<Row: View>(_ people: [UserProfile], @ViewBuilder row: @escaping (UserProfile) -> Row) -> some View {
        VStack(spacing: 0) {
            ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                if index > 0 { RowDivider(inset: 50) }
                row(person)
            }
        }
        .padding(.top, 4)
    }

    @ViewBuilder
    private var peoplePlaceholder: some View {
        if let peopleError {
            ErrorBanner(message: peopleError) { Task { await loadPeople() } }
                .padding(.top, 14)
        } else {
            loading
        }
    }

    private func followButton(_ person: UserProfile) -> some View {
        FollowButton(user: person, isFollowing: isFollowing(person)) { nowFollowing in
            peopleChanges += 1
            if nowFollowing {
                unfollowed.remove(person.id)
                if following?.contains(where: { $0.id == person.id }) == false { following?.append(person) }
            } else {
                unfollowed.insert(person.id)
            }
            Task { await loadFeed() }
        }
    }

    private func followerMenu(_ follower: UserProfile) -> some View {
        Menu {
            Button("Remove follower", systemImage: "person.badge.minus", role: .destructive) {
                followerToRemove = follower
                confirmRemove = true
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Options for \(follower.displayName)")
    }

    private func isFollowing(_ person: UserProfile) -> Bool {
        !unfollowed.contains(person.id) && following?.contains { $0.id == person.id } == true
    }

    private func sorted(_ people: [UserProfile]) -> [UserProfile] {
        people.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private func remove(_ follower: UserProfile) async throws {
        try await model.removeFollower(follower)
        peopleChanges += 1
        followers?.removeAll { $0.id == follower.id }
    }

    // MARK: Loading

    private func reload() async {
        await loadFeed()
        await loadPeople()
    }

    private func loadFeed() async {
        latestFeedLoad += 1
        let request = latestFeedLoad
        feedError = nil
        do {
            let loaded = try await model.loadFeed()
            if request == latestFeedLoad { feed = loaded }
        } catch {
            // Leaving the tab cancels the load, which is no error.
            if request == latestFeedLoad, !Task.isCancelled, feed == nil { feedError = error.localizedDescription }
        }
    }

    /// Both lists arrive together, so follow buttons beside followers are right from the start.
    private func loadPeople() async {
        let changes = peopleChanges
        peopleError = nil
        do {
            let loadedFollowing = try await model.loadFollowing()
            let loadedFollowers = try await model.loadFollowers()
            guard changes == peopleChanges else { return }
            following = loadedFollowing
            followers = loadedFollowers
            unfollowed = []
        } catch {
            if !Task.isCancelled, following == nil { peopleError = error.localizedDescription }
        }
    }
}
