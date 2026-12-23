import SwiftUI

/// Where the Friends tab's "Find people" buttons lead.
struct FindPeopleDestination: Hashable {}

/// Search for someone by name or username. Results follow the typing after a short pause, and
/// are only ever shown for what the field says now.
struct FindPeopleView: View {
    @Environment(AppModel.self) private var model

    /// What to search for. Blocking someone changes the token, so their result goes too.
    private struct Search: Equatable {
        var text: String
        var relationships: Int
    }

    /// Restarts the search task when the text changes, or when Return or Try again is pressed.
    private struct Trigger: Equatable {
        var search: Search
        var submissions: Int
    }

    private enum Outcome {
        case found([UserProfile])
        case failed(String)
    }

    @State private var query = ""
    @State private var isSearchPresented = false
    @State private var hasFocusedSearch = false
    @State private var submissions = 0
    @State private var handledSubmissions = 0
    /// The last finished search and what it was for.
    @State private var finished: (search: Search, outcome: Outcome)?
    /// Nil until loaded. Results wait for it, so their buttons are right from the start.
    @State private var following: Set<UUID>?
    /// Counts follow changes, so a list fetched before one can't undo it.
    @State private var followChanges = 0

    private static let shortestQuery = 2

    private var current: Search {
        // Usernames are shown as "@name", so accept them typed that way.
        let text = query.trimmed
        return Search(text: text.hasPrefix("@") ? String(text.dropFirst()).trimmed : text,
                      relationships: model.relationshipToken)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.spacing) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Theme.margin)
                .padding(.vertical, Theme.spacing)
                .stickersBelow(.people)
        }
        .screenBackground()
        .navigationTitle("Find people")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, isPresented: $isSearchPresented,
                    placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or username")
        .textInputAutocapitalization(.never)
        .autocorrectionDisabled()
        .onSubmit(of: .search) { submissions += 1 }
        .modifier(KeepsNavigationBar())
        .task(id: Trigger(search: current, submissions: submissions)) { await search(current) }
        .task {
            // Only on arrival, not on the way back from a profile.
            if !hasFocusedSearch {
                hasFocusedSearch = true
                isSearchPresented = true
            }
            try? await loadFollowing()
        }
    }

    @ViewBuilder
    private var content: some View {
        let search = current
        if search.text.isEmpty {
            hint("Search for people by name or username.")
        } else if search.text.count < Self.shortestQuery {
            hint("Type at least two characters.")
        } else if let finished, finished.search == search {
            switch finished.outcome {
            case .found(let people) where people.isEmpty:
                hint("No one matches \u{201C}\(query.trimmed)\u{201D}.")
            case .found(let people):
                // Plain rows on the ground, split by rules from the name onwards.
                VStack(spacing: 0) {
                    ForEach(Array(people.enumerated()), id: \.element.id) { index, person in
                        if index > 0 { RowDivider(inset: 50) }
                        row(person)
                    }
                }
            case .failed(let message):
                ErrorBanner(message: message) {
                    self.finished = nil
                    submissions += 1
                }
            }
        } else {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 40)
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text).font(.subheadline).foregroundStyle(Theme.inkSoft)
    }

    private func row(_ person: UserProfile) -> some View {
        PersonRow(person: person) {
            FollowButton(user: person, isFollowing: following?.contains(person.id) ?? false) { nowFollowing in
                followChanges += 1
                if nowFollowing { following?.insert(person.id) } else { following?.remove(person.id) }
            }
        }
    }

    // MARK: Loading

    /// Runs inside a task that the next keystroke cancels.
    private func search(_ search: Search) async {
        let isSubmitted = submissions != handledSubmissions
        handledSubmissions = submissions
        guard search.text.count >= Self.shortestQuery else { return }
        // Coming back from a profile restarts the task, but the answer is still here.
        if let finished, finished.search == search, case .found = finished.outcome { return }
        if !isSubmitted {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
        }
        let outcome: Outcome
        do {
            let people = try await model.searchUsers(search.text)
            if following == nil { try await loadFollowing() }
            outcome = .found(people)
        } catch {
            outcome = .failed(error.localizedDescription)
        }
        guard !Task.isCancelled else { return }
        finished = (search, outcome)
    }

    private func loadFollowing() async throws {
        let changes = followChanges
        let loaded = try await model.loadFollowing()
        if changes == followChanges { following = Set(loaded.map(\.id)) }
    }
}

/// Keeps the title and Back button in view while the search field is focused, where the
/// system allows it.
private struct KeepsNavigationBar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.1, *) {
            content.searchPresentationToolbarBehavior(.avoidHidingContent)
        } else {
            content
        }
    }
}
